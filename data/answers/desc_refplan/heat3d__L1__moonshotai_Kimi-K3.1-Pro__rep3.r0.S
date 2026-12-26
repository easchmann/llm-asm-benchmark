    .section .rodata
    .p2align 3
.LC_0_125:
    .double 0.125

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* r15 = 8*n*n, the byte distance between adjacent i-planes. */
    movq    %rsi, %r15
    imulq   %rsi, %r15
    shlq    $3, %r15

    vbroadcastsd .LC_0_125(%rip), %ymm15

    /* Each time step consists of an A->B and a B->A half-step. */
    addq    %rdi, %rdi

.Lhalf_step:
    movl    $1, %r8d                  /* i = 1 */

.Li_loop:
    movl    $1, %r9d                  /* j = 1 */

.Lj_loop:
    /* Form the source and destination pointers for line (i,j,0). */
    movq    %r8, %rax
    imulq   %rsi, %rax
    addq    %r9, %rax
    imulq   %rsi, %rax                /* element index (i*n+j)*n */
    movq    %rax, %r14
    leaq    (%rdx,%rax,8), %rax       /* source line */
    leaq    (%rcx,%r14,8), %r14       /* destination line */

    movq    %rax, %rbx
    subq    %r15, %rbx                /* line (i-1,j,0) */
    leaq    (%rax,%r15), %rbp         /* line (i+1,j,0) */

    movq    %rsi, %r11
    shlq    $3, %r11                  /* 8*n */
    movq    %rax, %r12
    subq    %r11, %r12                /* line (i,j-1,0) */
    leaq    (%rax,%r11), %r13         /* line (i,j+1,0) */

    movl    $1, %r10d                 /* k = 1 */

    /* Vector endpoint: 1 + ((n-2) & -4). */
    movq    %rsi, %r11
    subq    $2, %r11
    andq    $-4, %r11
    incq    %r11

.Lvector_test:
    cmpq    %r11, %r10
    jge     .Lscalar_setup

    /* ymm0 = centre, ymm1 = centre + centre. */
    vmovupd (%rax,%r10,8), %ymm0
    vaddpd  %ymm0, %ymm0, %ymm1

    /* i-direction contribution. */
    vmovupd (%rbp,%r10,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%rbx,%r10,8), %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm5

    /* j-direction contribution. */
    vmovupd (%r13,%r10,8), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r12,%r10,8), %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5

    /* k-direction contribution. */
    vmovupd 8(%rax,%r10,8), %ymm4
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%rax,%r10,8), %ymm4, %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm5, %ymm5

    vmovupd %ymm5, (%r14,%r10,8)

    addq    $4, %r10
    jmp     .Lvector_test

.Lscalar_setup:
    leaq    -1(%rsi), %r11             /* scalar endpoint: n-1 */

.Lscalar_test:
    cmpq    %r11, %r10
    jge     .Lrow_done

    /* xmm0 = centre, xmm1 = centre + centre. */
    vmovsd  (%rax,%r10,8), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1

    /* i-direction contribution. */
    vmovsd  (%rbp,%r10,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rbx,%r10,8), %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm5

    /* j-direction contribution. */
    vmovsd  (%r13,%r10,8), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r12,%r10,8), %xmm3, %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5

    /* k-direction contribution. */
    vmovsd  8(%rax,%r10,8), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%rax,%r10,8), %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5

    vmovsd  %xmm5, (%r14,%r10,8)

    incq    %r10
    jmp     .Lscalar_test

.Lrow_done:
    /* r11 still holds n-1, the exclusive i/j endpoint. */
    incq    %r9
    cmpq    %r11, %r9
    jl      .Lj_loop

    incq    %r8
    cmpq    %r11, %r8
    jl      .Li_loop

    xchgq   %rdx, %rcx                 /* swap source and destination */
    decq    %rdi
    jnz     .Lhalf_step

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
