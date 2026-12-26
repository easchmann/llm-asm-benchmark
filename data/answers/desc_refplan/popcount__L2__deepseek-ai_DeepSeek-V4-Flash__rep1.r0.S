.globl popcount

.section .text

popcount:
    # System V: rdi = n, rsi = a, rdx = counts

    # Load constants used across all iterations
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0F0F0F0F0F0F0F0F, %r10
    movabs $0x0101010101010101, %r11

loop:
    test %rdi, %rdi
    jz .done

    movq (%rsi), %rax          # v = a[i]

    # Step 1: 2-bit counts
    movq %rax, %rcx
    shrq $1, %rcx
    andq %r8, %rcx
    subq %rcx, %rax

    # Step 2: 4-bit counts
    movq %rax, %rcx
    andq %r9, %rcx             # low nibbles mask
    shrq $2, %rax
    andq %r9, %rax
    addq %rcx, %rax

    # Step 3: 8-bit counts
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r10, %rax

    # Step 4: multiply by 0x0101010101010101 and shift right 56
    imulq %r11, %rax
    shrq $56, %rax

    movq %rax, (%rdx)          # counts[i] = result

    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jmp loop

.done:
    ret
