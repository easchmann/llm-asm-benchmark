    .text
    .globl jacobi1d
    .p2align 4
    .type jacobi1d, @function
jacobi1d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdx, %r12
    movq %rcx, %r13
    movq %rsi, %r14
    movq %rdi, %r15

    movq %r14, %r11
    subq $2, %r11

    movsd .Lconst_1_3(%rip), %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0

    cmpq $0, %r11
    jle .Lfinish_outer

.Louter_loop:
    movq %r11, %r9
    shrq $2, %r9

    testq %r9, %r9
    je .Lscalar_A_start

    movq $0, %r10
.Lvec_loop_A:
    imulq $32, %r10, %rax
    addq %r12, %rax
    vmovupd 0(%rax), %ymm1
    vmovupd 8(%rax), %ymm2
    vmovupd 16(%rax), %ymm3

    vaddpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmulpd %ymm0, %ymm4, %ymm4

    imulq $32, %r10, %rax
    addq %r13, %rax
    addq $8, %rax
    vmovupd %ymm4, (%rax)

    incq %r10
    cmpq %r9, %r10
    jl .Lvec_loop_A

    jmp .Lscalar_A_start

.Lscalar_A_start:
    movq %r9, %rax
    shlq $2, %rax
    addq $1, %rax

.Lscalar_loop_A:
    cmpq %r11, %rax
    jg .Lpass1_done

    movsd -8(%r12, %rax, 8), %xmm1
    movsd (%r12, %rax, 8), %xmm2
    movsd 8(%r12, %rax, 8), %xmm3

    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2

    movsd %xmm2, (%r13, %rax, 8)

    incq %rax
    jmp .Lscalar_loop_A

.Lpass1_done:
    testq %r9, %r9
    je .Lscalar_B_start

    movq $0, %r10
.Lvec_loop_B:
    imulq $32, %r10, %rax
    addq %r13, %rax
    vmovupd 0(%rax), %ymm1
    vmovupd 8(%rax), %ymm2
    vmovupd 16(%rax), %ymm3

    vaddpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmulpd %ymm0, %ymm4, %ymm4

    imulq $32, %r10, %rax
    addq %r12, %rax
    addq $8, %rax
    vmovupd %ymm4, (%rax)

    incq %r10
    cmpq %r9, %r10
    jl .Lvec_loop_B

    jmp .Lscalar_B_start

.Lscalar_B_start:
    movq %r9, %rax
    shlq $2, %rax
    addq $1, %rax

.Lscalar_loop_B:
    cmpq %r11, %rax
    jg .Lnext_tstep

    movsd -8(%r13, %rax, 8), %xmm1
    movsd (%r13, %rax, 8), %xmm2
    movsd 8(%r13, %rax, 8), %xmm3

    addsd %xmm1, %xmm2
    addsd %xmm3, %xmm2
    mulsd %xmm0, %xmm2

    movsd %xmm2, (%r12, %rax, 8)

    incq %rax
    jmp .Lscalar_loop_B

.Lnext_tstep:
    decq %r15
    jg .Louter_loop

.Lfinish_outer:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .section .rodata
    .align 8
.Lconst_1_3:
    .double 0.3333333333333333

    .section .note.GNU-stack,"",@progbits

    .size jacobi1d, .Lfinish_outer - jacobi1d + 15
