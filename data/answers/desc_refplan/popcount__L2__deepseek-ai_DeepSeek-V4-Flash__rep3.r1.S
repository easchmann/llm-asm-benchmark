.globl popcount

popcount:
    # System V: rdi = n, rsi = a, rdx = counts
    # Use r8, r9, r10, r11 for constants

    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0F0F0F0F0F0F0F0F, %r10
    movabsq $0x0101010101010101, %r11

loop_start:
    # if (rdi == 0) done
    testq %rdi, %rdi
    jz loop_done

    # load a[i]
    movq (%rsi), %rax

    # v = v - ((v >> 1) & 0x5555...)
    movq %rax, %rcx
    shrq $1, %rcx
    andq %r8, %rcx
    subq %rcx, %rax

    # v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
    movq %rax, %rcx
    andq %r9, %rax
    shrq $2, %rcx
    andq %r9, %rcx
    addq %rcx, %rax

    # v = (v + (v >> 4)) & 0x0F0F...
    movq %rax, %rcx
    shrq $4, %rcx
    addq %rcx, %rax
    andq %r10, %rax

    # v = (v * 0x0101...) >> 56
    imulq %r11, %rax
    shrq $56, %rax

    # store counts[i] and advance
    movq %rax, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jmp loop_start

loop_done:
    ret
