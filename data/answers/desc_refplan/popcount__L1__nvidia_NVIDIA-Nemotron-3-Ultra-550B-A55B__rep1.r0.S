.section .text
.globl popcount
.type popcount, @function
popcount:
    # Load constant masks into caller-saved registers
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    movabs $0x0101010101010101, %r11

.Loop:
    mov (%rsi), %rax          # Load a[i] into rax

    # Step 1: 2-bit counts
    # v = v - ((v >> 1) & 0x5555...)
    mov %rax, %rcx
    shr $1, %rcx
    and %r8, %rcx
    sub %rcx, %rax

    # Step 2: 4-bit counts
    # v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    mov %rax, %rcx
    shr $2, %rcx
    and %r9, %rcx
    and %r9, %rax
    add %rcx, %rax

    # Step 3: 8-bit counts (each byte holds popcount of original byte)
    # v = (v + (v >> 4)) & 0x0F0F...
    mov %rax, %rcx
    shr $4, %rcx
    add %rcx, %rax
    and %r10, %rax

    # Step 4: Sum bytes via multiply and shift
    # v = (v * 0x0101...) >> 56  (top byte of low 64 bits holds the sum)
    imul %r11, %rax
    shr $56, %rax

    mov %rax, (%rdx)          # Store counts[i]

    add $8, %rsi              # Advance source pointer
    add $8, %rdx              # Advance destination pointer
    dec %rdi                  # Decrement element counter
    jnz .Loop                 # Loop while rdi != 0

    ret
.size popcount, .-popcount
