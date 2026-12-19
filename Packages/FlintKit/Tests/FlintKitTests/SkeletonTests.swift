import Testing
@testable import FlintKit
@Test func libraryLoads() { #expect(!FlintLibrary.library.componentNames.isEmpty) }
