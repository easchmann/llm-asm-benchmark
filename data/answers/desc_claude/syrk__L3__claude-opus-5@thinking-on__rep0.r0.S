    .text
    .globl  syrk
    .type   syrk, @function
/* void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *           rdi      rsi       xmm0          xmm1         rdx            rcx
 */
syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rsi, %rbx
    shlq    $3, %rbx                /* rbx = m*8  (A row stride in bytes) */
    movq    %rdi, %r15
    shlq    $3, %r15                /* r15 = n*8  (C row stride in bytes) */
    movq    %rcx, %r10              /* r10 = &A[i][0] */
    movq    %rdx, %r14              /* r14 = &C[i][0] */
    xorq    %r8, %r8                /* i = 0 */

.Li_loop:
    movq    %rcx, %r11              /* r11 = &A[j][0], j = 0 */
    xorq    %r9, %r9                /* j = 0 */

/* ---------------- process two j rows at a time (needs j+1 <= i) ------------- */
.Lpair_top:
    cmpq    %r8, %r9
    jge     .Lsingle_top            /* j >= i -> no full pair left */

    movq    %r10, %r12              /* pi  */
    movq    %r11, %r13              /* pj  */
    leaq    (%r11,%rbx), %rbp       /* pj1 */
    movq    %rsi, %rax              /* k counter = m */
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7

    cmpq    $8, %rax
    jl      .Lp_t4
.Lp_k8:
    vmovupd (%r12), %ymm2
    vmovupd 32(%r12), %ymm3
    vmulpd  (%r13), %ymm2, %ymm8
    vmulpd  32(%r13), %ymm3, %ymm9
    vmulpd  (%rbp), %ymm2, %ymm10
    vmulpd  32(%rbp), %ymm3, %ymm11
    vaddpd  %ymm8, %ymm4, %ymm4
    vaddpd  %ymm9, %ymm5, %ymm5
    vaddpd  %ymm10, %ymm6, %ymm6
    vaddpd  %ymm11, %ymm7, %ymm7
    addq    $64, %r12
    addq    $64, %r13
    addq    $64, %rbp
    subq    $8, %rax
    cmpq    $8, %rax
    jge     .Lp_k8

.Lp_t4:
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm7, %ymm6, %ymm6
    cmpq    $4, %rax
    jl      .Lp_h
    vmovupd (%r12), %ymm2
    vmulpd  (%r13), %ymm2, %ymm8
    vmulpd  (%rbp), %ymm2, %ymm10
    vaddpd  %ymm8, %ymm4, %ymm4
    vaddpd  %ymm10, %ymm6, %ymm6
    addq    $32, %r12
    addq    $32, %r13
    addq    $32, %rbp
    subq    $4, %rax

.Lp_h:                              /* horizontal reductions */
    vextractf128 $1, %ymm4, %xmm2
    vaddpd  %xmm2, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    vextractf128 $1, %ymm6, %xmm3
    vaddpd  %xmm3, %xmm6, %xmm6
    vunpckhpd %xmm6, %xmm6, %xmm3
    vaddsd  %xmm3, %xmm6, %xmm6

    testq   %rax, %rax
    jle     .Lp_fin
.Lp_s:
    vmovsd  (%r12), %xmm2
    vmulsd  (%r13), %xmm2, %xmm8
    vaddsd  %xmm8, %xmm4, %xmm4
    vmulsd  (%rbp), %xmm2, %xmm10
    vaddsd  %xmm10, %xmm6, %xmm6
    addq    $8, %r12
    addq    $8, %r13
    addq    $8, %rbp
    decq    %rax
    jnz     .Lp_s

.Lp_fin:
    vmovsd  (%r14,%r9,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%r9,8)

    vmovsd  8(%r14,%r9,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    vmovsd  %xmm3, 8(%r14,%r9,8)

    addq    $2, %r9
    leaq    (%r11,%rbx,2), %r11
    jmp     .Lpair_top

/* ---------------- possible single leftover j (j == i) ---------------------- */
.Lsingle_top:
    cmpq    %r8, %r9
    jg      .Lnext_i                /* j > i -> row finished */

    movq    %r10, %r12
    movq    %r11, %r13
    movq    %rsi, %rax
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    cmpq    $8, %rax
    jl      .Ls_t4
.Ls_k8:
    vmovupd (%r12), %ymm2
    vmovupd 32(%r12), %ymm3
    vmulpd  (%r13), %ymm2, %ymm2
    vmulpd  32(%r13), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm5, %ymm5
    addq    $64, %r12
    addq    $64, %r13
    subq    $8, %rax
    cmpq    $8, %rax
    jge     .Ls_k8

.Ls_t4:
    vaddpd  %ymm5, %ymm4, %ymm4
    cmpq    $4, %rax
    jl      .Ls_h
    vmovupd (%r12), %ymm2
    vmulpd  (%r13), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    addq    $32, %r12
    addq    $32, %r13
    subq    $4, %rax

.Ls_h:
    vextractf128 $1, %ymm4, %xmm2
    vaddpd  %xmm2, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4

    testq   %rax, %rax
    jle     .Ls_fin
.Ls_s:
    vmovsd  (%r12), %xmm2
    vmulsd  (%r13), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    addq    $8, %r12
    addq    $8, %r13
    decq    %rax
    jnz     .Ls_s

.Ls_fin:
    vmovsd  (%r14,%r9,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%r9,8)

.Lnext_i:
    addq    %rbx, %r10              /* A row i -> i+1 */
    addq    %r15, %r14              /* C row i -> i+1 */
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
