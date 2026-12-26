    .section .rodata
    .p2align 3
.Lheat3d_eighth:
    .double 0.125

    .text

    /* Execute one complete grid sweep.  rsi and rdi hold the source and
       destination pointers for i=1, j=0, k=0 respectively. */
    .macro HEAT3D_SWEEP
    movq    %r13, %r10
    subq    $2, %r10

.Lheat3d_i\@:
    leaq    (%rsi,%r14,1), %r8
    leaq    (%rdi,%r14,1), %r9
    movq    %r13, %r11
    subq    $2, %r11

.Lheat3d_j\@:
    movq    $1, %rax

.Lheat3d_vector_test\@:
    /* A packed iteration is valid when k+3 <= n-2,
       equivalently k+4 < n. */
    leaq    4(%rax), %rdx
    cmpq    %r13, %rdx
    jge     .Lheat3d_scalar_test\@

    leaq    (%r8,%rax,8), %rcx

    vmovupd (%rcx), %ymm0
    vaddpd  %ymm0, %ymm0, %ymm1

    /* i-direction contribution. */
    vmovupd (%rcx,%r15,1), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    movq    %rcx, %rdx
    subq    %r15, %rdx
    vmovupd (%rdx), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    /* j-direction contribution. */
    vmovupd (%rcx,%r14,1), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    movq    %rcx, %rdx
    subq    %r14, %rdx
    vmovupd (%rdx), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    /* k-direction contribution. */
    vmovupd 8(%rcx), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd -8(%rcx), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd %ymm0, (%r9,%rax,8)
    addq    $4, %rax
    jmp     .Lheat3d_vector_test\@

.Lheat3d_scalar_test\@:
    /* A scalar element remains when k <= n-2,
       equivalently k+1 < n. */
    leaq    1(%rax), %rdx
    cmpq    %r13, %rdx
    jge     .Lheat3d_row_done\@

    leaq    (%r8,%rax,8), %rcx

    vmovsd  (%rcx), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm1

    /* i-direction contribution. */
    vmovsd  (%rcx,%r15,1), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    movq    %rcx, %rdx
    subq    %r15, %rdx
    vmovsd  (%rdx), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    /* j-direction contribution. */
    vmovsd  (%rcx,%r14,1), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    movq    %rcx, %rdx
    subq    %r14, %rdx
    vmovsd  (%rdx), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    /* k-direction contribution. */
    vmovsd  8(%rcx), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  -8(%rcx), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    vmovsd  %xmm0, (%r9,%rax,8)
    incq    %rax
    jmp     .Lheat3d_scalar_test\@

.Lheat3d_row_done\@:
    addq    %r14, %r8
    addq    %r14, %r9
    decq    %r11
    jne     .Lheat3d_j\@

    addq    %r15, %rsi
    addq    %r15, %rdi
    decq    %r10
    jne     .Lheat3d_i\@
    .endm

    .p2align 4
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %rbx              /* original A */
    movq    %rcx, %rbp              /* original B */
    movq    %rdi, %r12              /* time steps remaining */
    movq    %rsi, %r13              /* n */

    leaq    0(,%rsi,8), %r14        /* rowBytes = 8*n */
    movq    %r14, %r15
    imulq   %rsi, %r15              /* planeBytes = 8*n*n */

    vbroadcastsd .Lheat3d_eighth(%rip), %ymm15

.Lheat3d_time_loop:
    /* A -> B */
    leaq    (%rbx,%r15,1), %rsi
    leaq    (%rbp,%r15,1), %rdi
    HEAT3D_SWEEP

    /* B -> A */
    leaq    (%rbp,%r15,1), %rsi
    leaq    (%rbx,%r15,1), %rdi
    HEAT3D_SWEEP

    decq    %r12
    jne     .Lheat3d_time_loop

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
