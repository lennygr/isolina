import PetCore

/// Localised names of styles, species and parts (Library and Pet Maker).
enum PetNames {
    static func style(_ s: PetRenderStyle) -> String {
        switch s {
        case .pixelKawaii: String(localized: "Pixel kawaii")
        case .softPastel: String(localized: "Soft pastel")
        case .claySticker: String(localized: "Clay sticker")
        }
    }

    static func species(_ s: PetSpecies) -> String {
        switch s {
        case .cat: String(localized: "Kitten")
        case .bunny: String(localized: "Bunny")
        case .hamster: String(localized: "Hamster")
        case .dog: String(localized: "Puppy")
        case .redPanda: String(localized: "Red panda")
        case .penguin: String(localized: "Penguin")
        case .bear: String(localized: "Bear cub")
        case .frog: String(localized: "Frog")
        case .unicorn: String(localized: "Unicorn")
        case .dragon: String(localized: "Little dragon")
        case .ghost: String(localized: "Little ghost")
        case .mochi: String(localized: "Mochi")
        case .other: String(localized: "Other")
        }
    }

    /// The animals "Create from photo" recognises (or lets one find).
    static func animal(_ a: PhotoAnimal) -> String {
        switch a {
        case .smallDog: String(localized: "Small dog")
        case .mediumDog: String(localized: "Medium dog")
        case .largeDog: String(localized: "Large dog")
        case .cat: String(localized: "Cat")
        case .rabbit: String(localized: "Rabbit")
        case .hamster: String(localized: "Hamster")
        case .guineaPig: String(localized: "Guinea pig")
        case .ferret: String(localized: "Ferret")
        case .chinchilla: String(localized: "Chinchilla")
        case .smallBird: String(localized: "Small bird")
        case .parrot: String(localized: "Parrot")
        case .chicken: String(localized: "Chicken")
        case .duck: String(localized: "Duck")
        case .fish: String(localized: "Fish")
        case .turtle: String(localized: "Turtle")
        case .lizard: String(localized: "Lizard or gecko")
        case .snake: String(localized: "Snake")
        case .frog: String(localized: "Frog")
        case .horse: String(localized: "Horse")
        case .donkey: String(localized: "Donkey")
        case .cow: String(localized: "Cow")
        case .pig: String(localized: "Pig")
        case .sheep: String(localized: "Sheep")
        case .goat: String(localized: "Goat")
        case .hedgehog: String(localized: "Hedgehog")
        case .fox: String(localized: "Fox")
        case .bear: String(localized: "Bear")
        case .panda: String(localized: "Panda")
        case .penguin: String(localized: "Penguin")
        case .monkey: String(localized: "Monkey")
        case .insect: String(localized: "Insect")
        }
    }

    static func body(_ b: PetBody) -> String {
        switch b {
        case .round: String(localized: "Round")
        case .chubby: String(localized: "Chubby")
        case .slim: String(localized: "Slim")
        case .egg: String(localized: "Egg")
        case .ghost: String(localized: "Little ghost")
        case .blob: String(localized: "Mochi")
        case .long: String(localized: "Long")
        }
    }

    static func ears(_ e: PetEars) -> String {
        switch e {
        case .none: String(localized: "None")
        case .cat: String(localized: "Kitten")
        case .fox: String(localized: "Fox")
        case .bunny: String(localized: "Bunny")
        case .bear: String(localized: "Bear cub")
        case .mouse: String(localized: "Mouse")
        case .puppy: String(localized: "Puppy")
        case .unicorn: String(localized: "Unicorn")
        case .dragon: String(localized: "Little dragon")
        case .frog: String(localized: "Frog")
        case .lop: String(localized: "Long and floppy")
        }
    }

    static func tail(_ t: PetTail) -> String {
        switch t {
        case .none: String(localized: "None")
        case .cat: String(localized: "Kitten")
        case .puff: String(localized: "Puff")
        case .fluffy: String(localized: "Fluffy")
        case .dragon: String(localized: "Little dragon")
        case .curl: String(localized: "Curl")
        }
    }

    static func eyes(_ e: PetEyes) -> String {
        switch e {
        case .sparkle: String(localized: "Sparkly")
        case .dot: String(localized: "Dots")
        case .big: String(localized: "Big")
        case .oval: String(localized: "Oval")
        }
    }

    static func cheeks(_ c: PetCheeks) -> String {
        switch c {
        case .none: String(localized: "None")
        case .blush: String(localized: "Soft blush")
        case .round: String(localized: "Round blush")
        case .heart: String(localized: "Heart blush")
        case .jowls: String(localized: "Droopy cheeks")
        }
    }

    static func mouth(_ m: PetMouth) -> String {
        switch m {
        case .cat: String(localized: "Kitten")
        case .smile: String(localized: "Smile")
        case .beak: String(localized: "Beak")
        case .fang: String(localized: "Fang")
        case .wide: String(localized: "Wide")
        case .tiny: String(localized: "Tiny")
        }
    }

    static func pattern(_ p: PetPattern) -> String {
        switch p {
        case .plain: String(localized: "Plain")
        case .belly: String(localized: "Belly")
        case .spots: String(localized: "Spots")
        case .stripes: String(localized: "Stripes")
        case .mask: String(localized: "Mask")
        case .socks: String(localized: "Socks")
        case .patch: String(localized: "Patch")
        case .mane: String(localized: "Mane")
        }
    }

    static func wings(_ w: PetWings) -> String {
        switch w {
        case .none: String(localized: "None")
        case .dragon: String(localized: "Little dragon")
        case .angel: String(localized: "Angel")
        }
    }

    static func category(_ c: LibraryCategory) -> String {
        switch c {
        case .dogsCats: String(localized: "Dogs and cats")
        case .cuddly: String(localized: "Cuddly animals")
        case .fantasy: String(localized: "Fantasy")
        case .food: String(localized: "Kawaii food")
        case .mine: String(localized: "My pets")
        case .created: String(localized: "Made by me")
        }
    }

    static func accessory(_ a: PetAccessory) -> String {
        switch a {
        case .bow: String(localized: "Bow")
        case .cap: String(localized: "Cap")
        case .crown: String(localized: "Crown")
        case .heartGlasses: String(localized: "Heart glasses")
        case .scarf: String(localized: "Scarf")
        case .headphones: String(localized: "Headphones")
        }
    }
}
