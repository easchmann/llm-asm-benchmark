.section .text
.globl sort8

# Macro for compare-exchange between two offsets relative to base pointer %r9
.macro SORT2 a, b
    mov \a(%r9), %rax
    mov \b(%r9), %rcx
    cmp %rcx, %rax
    jle 1f
    mov %rcx, \a(%r9)
    mov %rax, \b(%r9)
1:
.endm

sort8:
    mov %rdi, %r8          # r8 = n
    mov %rsi, %r9          # r9 = a
    test %r8, %r8
    jz   .Ldone

.Lloop:
    # Sort the current group of 8 longs with bubble sort (7 passes)

    # Pass 1
    SORT2 0,8
    SORT2 8,16
    SORT2 16,24
    SORT2 24,32
    SORT2 32,40
    SORT2 40,48
    SORT2 48,56

    # Pass 2
    SORT2 0,8
    SORT2 8,16
    SORT2 16,24
    SORT2 24,32
    SORT2 32,40
    SORT2 40,48

    # Pass 3
    SORT2 0,8
    SORT2 8,16
    SORT2 16,24
    SORT2 24,32
    SORT2 32,40

    # Pass 4
    SORT2 0,8
    SORT2 8,16
    SORT2 16,24
    SORT2 24,32

    # Pass 5
    SORT2 0,8
    SORT2 8,16
    SORT2 16,24

    # Pass 6
    SORT2 0,8
    SORT2 8,16

    # Pass 7
    SORT2 0,8

    add $64, %r9           # advance by 8 longs (64 bytes)
    sub $8, %r8            # decrease counter
    jnz .Lloop

.Ldone:
    ret

.section .note.GNU-stack,"",@progbits
