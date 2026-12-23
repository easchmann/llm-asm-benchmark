/* syrk: C := alpha*A*A' + beta*C  (lower triangle of C only)
 *
 * void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 *   for i in [0,n):
 *     for j in [0,i]:
 *       C[i*n+j] = beta*C[i*n+j] + alpha * sum_k A[i*m+k]*A[j*m+k]
 *
 * Only SSE2/AVX/AVX2 instructions are used (no FMA, no AVX-512).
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

    test    %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm14          /* alpha broadcast */
    vbroadcastsd %xmm1, %ymm15          /* beta  broadcast */

    mov     %rsi, %r14
    shl     $3, %r14                    /* r14 = m*8  (A row stride, bytes) */
    mov     %rdi, %r15
    shl     $3, %r15                    /* r15 = n*8  (C row stride, bytes) */

    mov     %rdx, %rax                  /* rax = &C[i][0]  */
    mov     %rcx, %r10                  /* r10 = &A[i][0]  */
    xor     %r8,  %r8                   /* i = 0           */

/* ------------------------------------------------------------------ */
.Li_loop:
    xor     %r9,  %r9                   /* j = 0           */
    mov     %rcx, %r11                  /* r11 = &A[j][0]  */
    mov     %r8,  %r12
    sub     $3,   %r12                  /* r12 = i-3 : limit for 4-wide j */

/* ---------------- four columns j..j+3 at a time -------------------- */
.Lj4_loop:
    cmp     %r12, %r9
    jg      .Lj1_loop

    vxorpd  %ymm4,  %ymm4,  %ymm4
    vxorpd  %ymm5,  %ymm5,  %ymm5
    vxorpd  %ymm6,  %ymm6,  %ymm6
    vxorpd  %ymm7,  %ymm7,  %ymm7
    vxorpd  %ymm9,  %ymm9,  %ymm9
    vxorpd  %ymm10, %ymm10, %ymm10
    vxorpd  %ymm11, %ymm11, %ymm11
    vxorpd  %ymm12, %ymm12, %ymm12

    lea     (%r11,%r14),   %rdx         /* &A[j+1][0] */
    lea     (%r11,%r14,2), %rsi         /* &A[j+2][0] */
    lea     (%rsi,%r14),   %rbp         /* &A[j+3][0] */

    xor     %r13, %r13                  /* k byte offset */
    mov     %r14, %rbx
    and     $-64, %rbx                  /* end of 8-double blocks */
    cmp     %rbx, %r13
    jge     .Lj4_k32

.Lj4_k64:
    vmovupd (%r10,%r13),    %ymm8
    vmovupd 32(%r10,%r13),  %ymm13
    vmulpd  (%r11,%r13),    %ymm8,  %ymm0
    vmulpd  32(%r11,%r13),  %ymm13, %ymm1
    vaddpd  %ymm0,  %ymm4,  %ymm4
    vaddpd  %ymm1,  %ymm9,  %ymm9
    vmulpd  (%rdx,%r13),    %ymm8,  %ymm2
    vmulpd  32(%rdx,%r13),  %ymm13, %ymm3
    vaddpd  %ymm2,  %ymm5,  %ymm5
    vaddpd  %ymm3,  %ymm10, %ymm10
    vmulpd  (%rsi,%r13),    %ymm8,  %ymm0
    vmulpd  32(%rsi,%r13),  %ymm13, %ymm1
    vaddpd  %ymm0,  %ymm6,  %ymm6
    vaddpd  %ymm1,  %ymm11, %ymm11
    vmulpd  (%rbp,%r13),    %ymm8,  %ymm2
    vmulpd  32(%rbp,%r13),  %ymm13, %ymm3
    vaddpd  %ymm2,  %ymm7,  %ymm7
    vaddpd  %ymm3,  %ymm12, %ymm12
    add     $64, %r13
    cmp     %rbx, %r13
    jl      .Lj4_k64

.Lj4_k32:
    vaddpd  %ymm9,  %ymm4, %ymm4
    vaddpd  %ymm10, %ymm5, %ymm5
    vaddpd  %ymm11, %ymm6, %ymm6
    vaddpd  %ymm12, %ymm7, %ymm7

    mov     %r14, %rbx
    and     $-32, %rbx                  /* end of 4-double blocks */
    cmp     %rbx, %r13
    jge     .Lj4_red

    vmovupd (%r10,%r13), %ymm8
    vmulpd  (%r11,%r13), %ymm8, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    vmulpd  (%rdx,%r13), %ymm8, %ymm1
    vaddpd  %ymm1, %ymm5, %ymm5
    vmulpd  (%rsi,%r13), %ymm8, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm6
    vmulpd  (%rbp,%r13), %ymm8, %ymm3
    vaddpd  %ymm3, %ymm7, %ymm7
    add     $32, %r13

.Lj4_red:
    /* horizontal reduction: ymm2 = [dot_j0, dot_j1, dot_j2, dot_j3] */
    vhaddpd %ymm5, %ymm4, %ymm0         /* [s0lo,s1lo,s0hi,s1hi] */
    vhaddpd %ymm7, %ymm6, %ymm1         /* [s2lo,s3lo,s2hi,s3hi] */
    vperm2f128 $0x20, %ymm1, %ymm0, %ymm2
    vperm2f128 $0x31, %ymm1, %ymm0, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    cmp     %r14, %r13
    jge     .Lj4_store

.Lj4_tail:                              /* leftover k, one at a time */
    vmovsd  (%r11,%r13), %xmm0
    vmovhpd (%rdx,%r13), %xmm0, %xmm0
    vmovsd  (%rsi,%r13), %xmm1
    vmovhpd (%rbp,%r13), %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm0, %ymm0
    vbroadcastsd (%r10,%r13), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    add     $8, %r13
    cmp     %r14, %r13
    jl      .Lj4_tail

.Lj4_store:
    vmulpd  %ymm14, %ymm2, %ymm2        /* alpha*dot */
    lea     (%rax,%r9,8), %rbx
    vmovupd (%rbx), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0        /* beta*C    */
    vaddpd  %ymm2,  %ymm0, %ymm0
    vmovupd %ymm0, (%rbx)

    add     $4, %r9
    lea     (%r11,%r14,4), %r11
    jmp     .Lj4_loop

/* ---------------- remaining single columns ------------------------- */
.Lj1_loop:
    cmp     %r8, %r9
    jg      .Li_next

    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    xor     %r13, %r13
    mov     %r14, %rbx
    and     $-64, %rbx
    cmp     %rbx, %r13
    jge     .Lj1_k32

.Lj1_k64:
    vmovupd (%r10,%r13),   %ymm8
    vmulpd  (%r11,%r13),   %ymm8, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    vmovupd 32(%r10,%r13), %ymm9
    vmulpd  32(%r11,%r13), %ymm9, %ymm1
    vaddpd  %ymm1, %ymm5, %ymm5
    add     $64, %r13
    cmp     %rbx, %r13
    jl      .Lj1_k64

.Lj1_k32:
    vaddpd  %ymm5, %ymm4, %ymm4
    mov     %r14, %rbx
    and     $-32, %rbx
    cmp     %rbx, %r13
    jge     .Lj1_red
    vmovupd (%r10,%r13), %ymm8
    vmulpd  (%r11,%r13), %ymm8, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    add     $32, %r13

.Lj1_red:
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0         /* scalar dot */

    cmp     %r14, %r13
    jge     .Lj1_store
.Lj1_tail:
    vmovsd  (%r10,%r13), %xmm1
    vmulsd  (%r11,%r13), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %r13
    cmp     %r14, %r13
    jl      .Lj1_tail

.Lj1_store:
    vmulsd  %xmm14, %xmm0, %xmm0        /* alpha*dot */
    vmovsd  (%rax,%r9,8), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1        /* beta*C    */
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax,%r9,8)

    inc     %r9
    add     %r14, %r11
    jmp     .Lj1_loop

/* ------------------------------------------------------------------ */
.Li_next:
    inc     %r8
    add     %r15, %rax
    add     %r14, %r10
    cmp     %rdi, %r8
    jl      .Li_loop

.Ldone:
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
