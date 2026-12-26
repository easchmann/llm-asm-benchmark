/* syrk: C[i][j] = beta*C[i][j] + alpha*sum_k A[i][k]*A[j][k], j <= i
 *
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * AVX/AVX2 only (no FMA, no AVX-512).
 */
    .text
    .globl  syrk
    .type   syrk, @function
syrk:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    vmovapd %xmm0, %xmm14           /* alpha */
    vmovapd %xmm1, %xmm15           /* beta  */

    test    %rdi, %rdi
    jle     .Lret

    mov     %rsi, %r8               /* r8 = m*8  (A row stride, bytes) */
    shl     $3, %r8
    mov     %rdi, %r9               /* r9 = n*8  (C row stride, bytes) */
    shl     $3, %r9

    mov     %rcx, %r11              /* r11 = A base   */
    mov     %r11, %r12              /* r12 = &A[i][0] */
    mov     %rdx, %r13              /* r13 = &C[i][0] */
    xor     %r10, %r10              /* i = 0 */

/* ------------------------------------------------------------------ */
.Li_loop:
    xor     %r14, %r14              /* j = 0 */
    mov     %r11, %r15              /* p0 = &A[j][0] */

.Lj_top:
    lea     3(%r14), %rax
    cmp     %r10, %rax
    jg      .Lj_single_check        /* need j+3 <= i for the 4-wide path */

/* ---------------- 4 columns of C at once ---------------- */
    lea     (%r15,%r8), %rbp        /* p1 = &A[j+1][0] */
    lea     (%rbp,%r8), %rdx        /* p2 = &A[j+2][0] */
    lea     (%rdx,%r8), %rcx        /* p3 = &A[j+3][0] */

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3
    vxorpd  %xmm9, %xmm9, %xmm9
    vxorpd  %xmm10, %xmm10, %xmm10
    vxorpd  %xmm11, %xmm11, %xmm11
    vxorpd  %xmm12, %xmm12, %xmm12

    mov     %rsi, %rax              /* k remaining */
    xor     %rbx, %rbx              /* byte offset into rows */
    sub     $8, %rax
    jb      .Lk4_tail4

.Lk4_loop8:
    vmovupd (%r12,%rbx), %ymm4
    vmovupd 32(%r12,%rbx), %ymm13
    vmovupd (%r15,%rbx), %ymm5
    vmovupd (%rbp,%rbx), %ymm6
    vmovupd (%rdx,%rbx), %ymm7
    vmovupd (%rcx,%rbx), %ymm8
    vmulpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm4, %ymm7, %ymm7
    vmulpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm1, %ymm1
    vaddpd  %ymm7, %ymm2, %ymm2
    vaddpd  %ymm8, %ymm3, %ymm3
    vmovupd 32(%r15,%rbx), %ymm5
    vmovupd 32(%rbp,%rbx), %ymm6
    vmovupd 32(%rdx,%rbx), %ymm7
    vmovupd 32(%rcx,%rbx), %ymm8
    vmulpd  %ymm13, %ymm5, %ymm5
    vmulpd  %ymm13, %ymm6, %ymm6
    vmulpd  %ymm13, %ymm7, %ymm7
    vmulpd  %ymm13, %ymm8, %ymm8
    vaddpd  %ymm5, %ymm9, %ymm9
    vaddpd  %ymm6, %ymm10, %ymm10
    vaddpd  %ymm7, %ymm11, %ymm11
    vaddpd  %ymm8, %ymm12, %ymm12
    add     $64, %rbx
    sub     $8, %rax
    jae     .Lk4_loop8

.Lk4_tail4:
    add     $8, %rax                /* 0..7 elements left */
    vaddpd  %ymm9, %ymm0, %ymm0
    vaddpd  %ymm10, %ymm1, %ymm1
    vaddpd  %ymm11, %ymm2, %ymm2
    vaddpd  %ymm12, %ymm3, %ymm3
    cmp     $4, %rax
    jb      .Lk4_reduce

    vmovupd (%r12,%rbx), %ymm4
    vmovupd (%r15,%rbx), %ymm5
    vmovupd (%rbp,%rbx), %ymm6
    vmovupd (%rdx,%rbx), %ymm7
    vmovupd (%rcx,%rbx), %ymm8
    vmulpd  %ymm4, %ymm5, %ymm5
    vmulpd  %ymm4, %ymm6, %ymm6
    vmulpd  %ymm4, %ymm7, %ymm7
    vmulpd  %ymm4, %ymm8, %ymm8
    vaddpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm1, %ymm1
    vaddpd  %ymm7, %ymm2, %ymm2
    vaddpd  %ymm8, %ymm3, %ymm3
    add     $32, %rbx
    sub     $4, %rax

.Lk4_reduce:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    test    %rax, %rax
    jz      .Lk4_fin
.Lk4_scalar:
    vmovsd  (%r12,%rbx), %xmm4
    vmovsd  (%r15,%rbx), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  (%rbp,%rbx), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vmovsd  (%rdx,%rbx), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmovsd  (%rcx,%rbx), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    add     $8, %rbx
    dec     %rax
    jnz     .Lk4_scalar

.Lk4_fin:
    lea     (%r13,%r14,8), %rax     /* &C[i][j] */
    vmulsd  %xmm14, %xmm0, %xmm0
    vmulsd  %xmm14, %xmm1, %xmm1
    vmulsd  %xmm14, %xmm2, %xmm2
    vmulsd  %xmm14, %xmm3, %xmm3
    vmovsd  0(%rax), %xmm4
    vmovsd  8(%rax), %xmm5
    vmovsd  16(%rax), %xmm6
    vmovsd  24(%rax), %xmm7
    vmulsd  %xmm15, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm5, %xmm5
    vmulsd  %xmm15, %xmm6, %xmm6
    vmulsd  %xmm15, %xmm7, %xmm7
    vaddsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm1, %xmm1
    vaddsd  %xmm6, %xmm2, %xmm2
    vaddsd  %xmm7, %xmm3, %xmm3
    vmovsd  %xmm0, 0(%rax)
    vmovsd  %xmm1, 8(%rax)
    vmovsd  %xmm2, 16(%rax)
    vmovsd  %xmm3, 24(%rax)

    add     $4, %r14                /* j += 4 */
    lea     (%rcx,%r8), %r15        /* p0 = p3 + stride */
    jmp     .Lj_top

/* ---------------- one column of C at a time ---------------- */
.Lj_single_check:
    cmp     %r10, %r14
    ja      .Li_next

.Lj_single:
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    mov     %rsi, %rax
    xor     %rbx, %rbx
    sub     $8, %rax
    jb      .Ls_tail4

.Ls_loop8:
    vmovupd (%r12,%rbx), %ymm2
    vmovupd 32(%r12,%rbx), %ymm3
    vmulpd  (%r15,%rbx), %ymm2, %ymm2
    vmulpd  32(%r15,%rbx), %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $64, %rbx
    sub     $8, %rax
    jae     .Ls_loop8

.Ls_tail4:
    add     $8, %rax
    vaddpd  %ymm1, %ymm0, %ymm0
    cmp     $4, %rax
    jb      .Ls_reduce
    vmovupd (%r12,%rbx), %ymm2
    vmulpd  (%r15,%rbx), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $32, %rbx
    sub     $4, %rax

.Ls_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    test    %rax, %rax
    jz      .Ls_fin
.Ls_scalar:
    vmovsd  (%r12,%rbx), %xmm2
    vmulsd  (%r15,%rbx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    add     $8, %rbx
    dec     %rax
    jnz     .Ls_scalar

.Ls_fin:
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  (%r13,%r14,8), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%r14,8)

    add     %r8, %r15               /* next A row */
    inc     %r14
    cmp     %r10, %r14
    jbe     .Lj_single

/* ------------------------------------------------------------------ */
.Li_next:
    add     %r8, %r12               /* &A[i+1][0] */
    add     %r9, %r13               /* &C[i+1][0] */
    inc     %r10
    cmp     %rdi, %r10
    jb      .Li_loop

.Lret:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
