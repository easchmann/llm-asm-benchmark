    .section .rodata
    .p2align 3
.Lheat3d_eighth:
    .double 0.125

    /*
     * One complete sweep from \src to \dst.
     *
     * Long-lived registers:
     *   r12 = n, rbp = 8*n, rbx = 8*n*n, rdi = 8*(n-2)
     *   r15 = remaining time steps
     */
    .macro SWEEP src, dst
    movq    %r12, %r8
    subq    $2, %r8                 /* number of interior i planes */

    movq    \src, %r9
    addq    %rbx, %r9
    addq    %rbp, %r9
    addq    $8, %r9                 /* source (1,1,1) */

    movq    \dst, %r10
    addq    %rbx, %r10
    addq    %rbp, %r10
    addq    $8, %r10                /* destination (1,1,1) */

.Lsweep_i\@:
    movq    %r12, %r11
    subq    $2, %r11                /* number of interior j rows */

.Lsweep_j\@:
    movq    %r9, %rax               /* source cursor at k = 1 */
    movq    %r10, %rdx              /* destination cursor at k = 1 */
    leaq    (%rax,%rdi), %rcx       /* source address at k = n-1 */

.Lsweep_vector_check\@:
    leaq    32(%rax), %rsi
    cmpq    %rcx, %rsi
    ja      .Lsweep_scalar_check\@

    /* c and 2*c */
    vmovupd (%rax), %ymm0
    vaddpd  %ymm0, %ymm0, %ymm4

    /* D_i */
    vmovupd (%rax,%rbx), %ymm1
    vsubpd  %ymm4, %ymm1, %ymm1
    movq    %rax, %rsi
    subq    %rbx, %rsi
    vmovupd (%rsi), %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    /* D_j */
    vmovupd (%rax,%rbp), %ymm2
    vsubpd  %ymm4, %ymm2, %ymm2
    movq    %rax, %rsi
    subq    %rbp, %rsi
    vmovupd (%rsi), %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    /* D_k */
    vmovupd 8(%rax), %ymm3
    vsubpd  %ymm4, %ymm3, %ymm3
    vmovupd -8(%rax), %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    /* c + 0.125 * (D_i + D_j + D_k) */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)

    addq    $32, %rax
    addq    $32, %rdx
    jmp     .Lsweep_vector_check\@

.Lsweep_scalar_check\@:
    cmpq    %rcx, %rax
    jae     .Lsweep_row_done\@

    /* Scalar form of the same stencil. */
    vmovsd  (%rax), %xmm0
    vaddsd  %xmm0, %xmm0, %xmm4

    vmovsd  (%rax,%rbx), %xmm1
    vsubsd  %xmm4, %xmm1, %xmm1
    movq    %rax, %rsi
    subq    %rbx, %rsi
    vmovsd  (%rsi), %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    vmovsd  (%rax,%rbp), %xmm2
    vsubsd  %xmm4, %xmm2, %xmm2
    movq    %rax, %rsi
    subq    %rbp, %rsi
    vmovsd  (%rsi), %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  8(%rax), %xmm3
    vsubsd  %xmm4, %xmm3, %xmm3
    vmovsd  -8(%rax), %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)

    addq    $8, %rax
    addq    $8, %rdx
    jmp     .Lsweep_scalar_check\@

.Lsweep_row_done\@:
    addq    %rbp, %r9
    addq    %rbp, %r10
    decq    %r11
    jne     .Lsweep_j\@

    /*
     * The j loop advanced the bases by (n-2)*R.  Adding 2*R
     * makes the total advance n*R, exactly one i plane.
     */
    addq    %rbp, %r9
    addq    %rbp, %r9
    addq    %rbp, %r10
    addq    %rbp, %r10

    decq    %r8
    jne     .Lsweep_i\@
    .endm

    .text
    .p2align 4
    .globl heat3d
    .type heat3d, @function
heat3d:
    testq   %rdi, %rdi
    jle     .Lheat3d_no_work
    cmpq    $3, %rsi
    jl      .Lheat3d_no_work

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15              /* remaining time steps */
    movq    %rsi, %r12              /* n */
    movq    %rdx, %r13              /* original A */
    movq    %rcx, %r14              /* original B */

    leaq    0(,%r12,8), %rbp        /* R = 8*n */
    movq    %r12, %rax
    imulq   %r12, %rax
    leaq    0(,%rax,8), %rbx        /* S = 8*n*n */
    leaq    -16(,%r12,8), %rdi      /* M = 8*(n-2) */

    vbroadcastsd .Lheat3d_eighth(%rip), %ymm15

.Lheat3d_time_loop:
    SWEEP   %r13, %r14              /* A -> B */
    SWEEP   %r14, %r13              /* B -> A */

    decq    %r15
    jne     .Lheat3d_time_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Lheat3d_no_work:
    vzeroupper
    ret

    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
