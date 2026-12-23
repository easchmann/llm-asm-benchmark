    .file   "heat3d.S"
    .globl  heat3d
    .type   heat3d, @function
    .text

heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rbx

    movq    %rdi, %r15
    movq    %rsi, %r14
    movq    %rdx, %r12
    movq    %rcx, %r13

    cmpq    $0, %r15
    jle     .Lret
    cmpq    $3, %r14
    jl      .Lret

    movq    %r12, %r11
    movq    %r13, %rbx

.Lsteps:
    movq    $1, %r8
.Li:
    movq    $1, %r9
.Lj:
    movq    $1, %r10
.Lk:
    /* Save idx in rax before clobbering */
    movq    %r8,  %rax
    imulq   %r14, %rax
    addq    %r9,  %rax
    imulq   %r14, %rax
    addq    %r10, %rax
    /* rax = idx, keep it safe by using rsi */
    movq    %rax, %rsi

    /* center_addr = r11 + 8*idx */
    movq    %rsi, %rax
    leaq    (%r11, %rax, 8), %rax

    movsd   .Lc125, %xmm0
    movsd   .Lc2,   %xmm1

    movsd   (%rax), %xmm2

    movq    %r14, %rcx
    salq    $3, %rcx
    leaq    (%rax, %rcx), %rdx
    subq    %rcx, %rdx
    movsd   (%rdx), %xmm3

    leaq    (%rax, %rcx, 2), %rdx
    movsd   (%rdx), %xmm4

    movsd   %xmm2, %xmm5
    addsd   %xmm1, %xmm5
    movsd   %xmm4, %xmm6
    subsd   %xmm5, %xmm6
    addsd   %xmm3, %xmm6

    movq    %r14, %rcx
    imulq   %r14, %rcx
    salq    $3, %rcx
    leaq    (%rax, %rcx), %rdx
    subq    %rcx, %rdx
    movsd   (%rdx), %xmm5

    leaq    (%rax, %rcx, 2), %rdx
    movsd   (%rdx), %xmm4

    movsd   %xmm2, %xmm3
    addsd   %xmm1, %xmm3
    movsd   %xmm4, %xmm7
    subsd   %xmm3, %xmm7
    addsd   %xmm5, %xmm7
    addsd   %xmm7, %xmm6

    movq    %rax, %rdx
    subq    $8, %rdx
    movsd   (%rdx), %xmm5

    addq    $16, %rdx
    movsd   (%rdx), %xmm4

    movsd   %xmm2, %xmm3
    addsd   %xmm1, %xmm3
    movsd   %xmm4, %xmm7
    subsd   %xmm3, %xmm7
    addsd   %xmm5, %xmm7
    addsd   %xmm7, %xmm6

    mulsd   %xmm0, %xmm6
    addsd   %xmm2, %xmm6

    movq    %rsi, %rax
    leaq    (%rbx, %rax, 8), %rax
    movsd   %xmm6, (%rax)

    /* Next k */
    addq    $1, %r10
    movq    %r14, %rax
    subq    $2, %rax
    cmpq    %rax, %r10
    jle     .Lk
    /* Next j */
    addq    $1, %r9
    movq    %r14, %rax
    subq    $2, %rax
    cmpq    %rax, %r9
    jle     .Lj
    /* Next i */
    addq    $1, %r8
    movq    %r14, %rax
    subq    $2, %rax
    cmpq    %rax, %r8
    jle     .Li

    /* Swap src and dst */
    movq    %r11, %r10
    movq    %rbx, %r11
    movq    %r10, %rbx

    /* Decrement tsteps */
    decq    %r15
    cmpq    $0, %r15
    jg      .Lsteps

.Lret:
    popq    %rbx
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size   heat3d, .-heat3d

.Lc125:
    .quad   4591645608960000000
.Lc2:
    .quad   4607182418800017408

    .section .note.GNU-stack,"",@progbits
