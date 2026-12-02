//
//  RawLock.swift — verrou minuscule, utilisable en contexte async.
//
//  Pourquoi : NSLock n'est pas Sendable. Appeler lock()/unlock() depuis une
//  fonction async est une erreur en mode Swift 6 (l'objet peut traverser un
//  point de suspension, donc une autre tâche peut le manipuler entre les deux).
//  os_unfair_lock est un simple struct C : on l'enferme dans une classe
//  @unchecked Sendable et on n'expose qu'une méthode **synchrone**, ce qui
//  supprime le risque par construction — le verrou est toujours pris et rendu
//  dans la même tâche, sans suspension possible au milieu.
//

import Foundation
import os

final class RawLock: @unchecked Sendable {
    private let l = UnsafeMutablePointer<os_unfair_lock>.allocate(capacity: 1)

    init() { l.initialize(to: os_unfair_lock()) }
    deinit { l.deinitialize(count: 1); l.deallocate() }

    /// Exécute `body` verrou fermé. Jamais async, jamais de suspension à l'intérieur.
    func with<T>(_ body: () -> T) -> T {
        os_unfair_lock_lock(l)
        defer { os_unfair_lock_unlock(l) }
        return body()
    }
}
