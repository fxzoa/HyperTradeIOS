import Foundation
import P256K

extension HyperliquidExchangeSigner {
    // MARK: - Formatting rules aligned with hl-trade-rs

    public static func priceDecimals(for px: Double, szDecimals: Int) -> Int {
        TrimNumberFormatter.hyperliquidPriceDecimals(for: px, szDecimals: szDecimals)
    }

    public static func formatHLPrice(_ px: Double, szDecimals: Int) throws -> String {
        guard px.isFinite, px > 0 else {
            throw HyperliquidSignerError.invalidPrice("Price must be positive and finite")
        }
        return TrimNumberFormatter.format(px, maxDecimals: priceDecimals(for: px, szDecimals: szDecimals))
    }

    public static func formatHLSize(_ sz: Double, szDecimals: Int) throws -> String {
        guard sz.isFinite, sz > 0 else {
            throw HyperliquidSignerError.invalidSize("Size must be positive and finite")
        }
        let trimmed = TrimNumberFormatter.format(sz, maxDecimals: max(0, szDecimals))
        guard trimmed != "0" else {
            throw HyperliquidSignerError.invalidSize("Order size rounds to 0 with szDecimals=\(szDecimals)")
        }
        return trimmed
    }

    // MARK: - EIP-712 Phantom Agent signing

    public static func computeActionHash(msgpackAction: Data, nonce: UInt64) -> Data {
        var bytes = msgpackAction
        var be = nonce.bigEndian
        withUnsafeBytes(of: &be) { bytes.append(contentsOf: $0) }
        bytes.append(0x00) // no vault address
        return Keccak256.hash(bytes)
    }

    public static func computeAgentEIP712Digest(network: HyperliquidNetwork, connectionId: Data) -> Data {
        let domainTypeHash = Keccak256.hash("EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)")
        let nameHash = Keccak256.hash("Exchange")
        let versionHash = Keccak256.hash("1")
        var chainIdWord = Data(repeating: 0, count: 32)
        let chainIdBE = UInt64(1337).bigEndian
        withUnsafeBytes(of: chainIdBE) { ptr in
            chainIdWord.replaceSubrange(24..<32, with: ptr)
        }
        let verifyingContractWord = Data(repeating: 0, count: 32)

        var domainEncoded = Data()
        domainEncoded.append(domainTypeHash)
        domainEncoded.append(nameHash)
        domainEncoded.append(versionHash)
        domainEncoded.append(chainIdWord)
        domainEncoded.append(verifyingContractWord)
        let domainSeparator = Keccak256.hash(domainEncoded)

        let agentTypeHash = Keccak256.hash("Agent(string source,bytes32 connectionId)")
        let sourceHash = Keccak256.hash(network.agentSource)
        var structEncoded = Data()
        structEncoded.append(agentTypeHash)
        structEncoded.append(sourceHash)
        structEncoded.append(connectionId)
        let structHash = Keccak256.hash(structEncoded)

        var digestInput = Data([0x19, 0x01])
        digestInput.append(domainSeparator)
        digestInput.append(structHash)
        return Keccak256.hash(digestInput)
    }

    public static func signL1Action(
        msgpackAction: Data,
        nonce: UInt64,
        network: HyperliquidNetwork,
        privateKeyHex: String
    ) throws -> HyperliquidSignature {
        guard let keyBytes = Data(hexString: privateKeyHex), keyBytes.count == 32 else {
            throw HyperliquidSignerError.invalidPrivateKey
        }
        let privateKey = try P256K.Recovery.PrivateKey(dataRepresentation: keyBytes)
        let connectionId = computeActionHash(msgpackAction: msgpackAction, nonce: nonce)
        let digestData = computeAgentEIP712Digest(network: network, connectionId: connectionId)
        let digest = RawDigest(bytes: Array(digestData))
        let recoverable = try privateKey.signature(for: digest)
        let compact = try recoverable.compactRepresentation
        let rawSig = compact.signature
        guard rawSig.count == 64 else {
            throw HyperliquidSignerError.invalidPrivateKey
        }
        let r = "0x" + rawSig.prefix(32).hexString
        let s = "0x" + rawSig.suffix(32).hexString
        let v = 27 + Int(compact.recoveryId)
        return HyperliquidSignature(r: r, s: s, v: v)
    }

    // MARK: - Wire encoding (exact field order matching hl-trade-rs)

    public static func encodeOrderWire(
        into encoder: inout MsgPackEncoder,
        assetId: UInt32,
        isBuy: Bool,
        limitPx: String,
        sz: String,
        reduceOnly: Bool,
        tif: String
    ) {
        encoder.writeMapHeader(count: 6)
        encoder.writeString("a"); encoder.writeUInt(UInt64(assetId))
        encoder.writeString("b"); encoder.writeBool(isBuy)
        encoder.writeString("p"); encoder.writeString(limitPx)
        encoder.writeString("s"); encoder.writeString(sz)
        encoder.writeString("r"); encoder.writeBool(reduceOnly)
        encoder.writeString("t")
        encoder.writeMapHeader(count: 1)
        encoder.writeString("limit")
        encoder.writeMapHeader(count: 1)
        encoder.writeString("tif"); encoder.writeString(tif)
    }

    public static func encodeOrderAction(
        assetId: UInt32,
        isBuy: Bool,
        limitPx: String,
        sz: String,
        reduceOnly: Bool,
        tif: String
    ) -> Data {
        var enc = MsgPackEncoder()
        enc.writeMapHeader(count: 3)
        enc.writeString("type"); enc.writeString("order")
        enc.writeString("orders")
        enc.writeArrayHeader(count: 1)
        encodeOrderWire(into: &enc, assetId: assetId, isBuy: isBuy, limitPx: limitPx, sz: sz, reduceOnly: reduceOnly, tif: tif)
        enc.writeString("grouping"); enc.writeString("na")
        return enc.buffer
    }

    public static func encodeCancelAction(assetId: UInt32, oid: UInt64) -> Data {
        var enc = MsgPackEncoder()
        enc.writeMapHeader(count: 2)
        enc.writeString("type"); enc.writeString("cancel")
        enc.writeString("cancels")
        enc.writeArrayHeader(count: 1)
        enc.writeMapHeader(count: 2)
        enc.writeString("a"); enc.writeUInt(UInt64(assetId))
        enc.writeString("o"); enc.writeUInt(oid)
        return enc.buffer
    }

    public static func encodeModifyAction(
        oid: UInt64,
        assetId: UInt32,
        isBuy: Bool,
        limitPx: String,
        sz: String,
        reduceOnly: Bool,
        tif: String
    ) -> Data {
        var enc = MsgPackEncoder()
        enc.writeMapHeader(count: 3)
        enc.writeString("type"); enc.writeString("modify")
        enc.writeString("oid"); enc.writeUInt(oid)
        enc.writeString("order")
        encodeOrderWire(into: &enc, assetId: assetId, isBuy: isBuy, limitPx: limitPx, sz: sz, reduceOnly: reduceOnly, tif: tif)
        return enc.buffer
    }

    public static func encodeTriggerOrderAction(
        assetId: UInt32,
        isBuy: Bool,
        limitPx: String,
        sz: String,
        reduceOnly: Bool,
        triggerPx: String,
        isMarket: Bool = true,
        tpsl: String = "sl"
    ) -> Data {
        var enc = MsgPackEncoder()
        enc.writeMapHeader(count: 3)
        enc.writeString("type"); enc.writeString("order")
        enc.writeString("orders")
        enc.writeArrayHeader(count: 1)
        enc.writeMapHeader(count: 6)
        enc.writeString("a"); enc.writeUInt(UInt64(assetId))
        enc.writeString("b"); enc.writeBool(isBuy)
        enc.writeString("p"); enc.writeString(limitPx)
        enc.writeString("s"); enc.writeString(sz)
        enc.writeString("r"); enc.writeBool(reduceOnly)
        enc.writeString("t")
        enc.writeMapHeader(count: 1)
        enc.writeString("trigger")
        enc.writeMapHeader(count: 3)
        enc.writeString("isMarket"); enc.writeBool(isMarket)
        enc.writeString("triggerPx"); enc.writeString(triggerPx)
        enc.writeString("tpsl"); enc.writeString(tpsl)
        enc.writeString("grouping"); enc.writeString("na")
        return enc.buffer
    }

    // MARK: - HyperliquidExchangeSigning
}
