.globl histogram
histogram:
    xor %rax, %rax
    xor %r8, %r8

.init_loop:
    cmp %rdx, %r8
    jge .init_done

    mov %rdx, %r9
    sub %r8, %r9
    cmp $4, %r9
    jl .init_single

    vpxor %ymm0, %ymm0, %ymm0
    vmovdqu %ymm0, (%rcx, %r8, 8)
    add $4, %r8
    jmp .init_loop

.init_single:
    movq $0, (%rcx, %r8, 8)
    inc %r8
    jmp .init_loop

.init_done:
    xor %r9, %r9

.count_loop:
    cmp %rdi, %r9
    jge .count_done

    mov (%rsi, %r9, 8), %r10
    addq $1, (%rcx, %r10, 8)

    inc %r9
    jmp .count_loop

.count_done:
    ret
