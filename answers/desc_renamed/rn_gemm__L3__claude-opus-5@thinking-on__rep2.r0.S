    .text
    .globl blend_product
    .type   blend_product, @function

/* void blend_product(double *P, const double *U, double s, const double *V,
 *                    long rows, double t, long cols, long inner)
 *   rdi = P, rsi = U, xmm0 = s, rdx = V, rcx = rows, xmm1 = t,
 *   r8 = cols, r9 = inner
 *
 * P[i + j*rows] = t*P[i + j*rows] + s * sum_k U[i + k*rows]*V[k + j*inner]
 *
 * stack frame:
 *   16(%rsp) : U block pointer (U + k*rows*8)
 *   24(%rsp) : remaining k count
 *   32(%rsp) : s
 *   40(%rsp) : t
 */
blend_product:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $72, %rsp

    vmovsd  %xmm0, 32(%rsp)             /* s */
    vmovsd  %xmm1, 40(%rsp)             /* t */
    vbroadcastsd 32(%rsp), %ymm14       /* ymm14 = {s,s,s,s} */
    vbroadcastsd 40(%rsp), %ymm15       /* ymm15 = {t,t,t,t} */

    mov     %rcx, %r13
    shl     $3, %r13                    /* r13 = rows*8  (column stride of P,U) */
    mov     %r9, %r14
    shl     $3, %r14                    /* r14 = inner*8 (column stride of V)   */

/* ---------------- loop over columns j ---------------- */
.Lcol:
    /* ---- phase 1: P[:,j] *= t ---- */
    mov     %rdi, %rax                  /* running P pointer */
    mov     %rcx, %r10                  /* i count */
    sub     $4, %r10
    jb      .Lscale_tail
.Lscale4:
    vmovupd (%rax), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    add     $32, %rax
    sub     $4, %r10
    jae     .Lscale4
.Lscale_tail:
    add     $4, %r10
    jz      .Lk_setup
.Lscale1:
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    add     $8, %rax
    dec     %r10
    jnz     .Lscale1

/* ---- phase 2: P[:,j] += sum_k (s*V[k,j]) * U[:,k] ---- */
.Lk_setup:
    movq    %rsi, 16(%rsp)              /* U block pointer = U (k = 0) */
    movq    %r9,  24(%rsp)              /* k remaining = inner         */
    mov     %rdx, %r11                  /* V pointer = &V[0 + j*inner] */
    cmpq    $4, 24(%rsp)
    jb      .Lk_tail

/* ======== 4 values of k per iteration ======== */
.Lk4:
    vbroadcastsd   (%r11), %ymm4
    vbroadcastsd  8(%r11), %ymm5
    vbroadcastsd 16(%r11), %ymm6
    vbroadcastsd 24(%r11), %ymm7
    vmulpd  %ymm14, %ymm4, %ymm4        /* a0 = s*V[k+0,j] */
    vmulpd  %ymm14, %ymm5, %ymm5        /* a1 = s*V[k+1,j] */
    vmulpd  %ymm14, %ymm6, %ymm6        /* a2 = s*V[k+2,j] */
    vmulpd  %ymm14, %ymm7, %ymm7        /* a3 = s*V[k+3,j] */
    add     $32, %r11

    mov     16(%rsp), %rbx              /* U0 = U + k*rows*8       */
    lea     (%rbx,%r13), %rbp           /* U1 */
    lea     (%rbp,%r13), %r12           /* U2 */
    lea     (%r12,%r13), %r15           /* U3 */
    lea     (%r15,%r13), %rax
    mov     %rax, 16(%rsp)              /* U block += 4*rows*8 */

    mov     %rdi, %rax                  /* running P pointer */
    mov     %rcx, %r10                  /* i count */
    sub     $4, %r10
    jb      .Lk4_itail
.Lk4_i4:
    vmovupd (%rax), %ymm0
    vmovupd (%rbx), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rbp), %ymm2
    vmulpd  %ymm5, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd (%r12), %ymm3
    vmulpd  %ymm6, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmovupd (%r15), %ymm8
    vmulpd  %ymm7, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    add     $32, %rax
    add     $32, %rbx
    add     $32, %rbp
    add     $32, %r12
    add     $32, %r15
    sub     $4, %r10
    jae     .Lk4_i4
.Lk4_itail:
    add     $4, %r10
    jz      .Lk4_next
.Lk4_i1:
    vmovsd  (%rax), %xmm0
    vmovsd  (%rbx), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rbp), %xmm2
    vmulsd  %xmm5, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  (%r12), %xmm3
    vmulsd  %xmm6, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  (%r15), %xmm8
    vmulsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    add     $8, %rax
    add     $8, %rbx
    add     $8, %rbp
    add     $8, %r12
    add     $8, %r15
    dec     %r10
    jnz     .Lk4_i1
.Lk4_next:
    subq    $4, 24(%rsp)
    cmpq    $4, 24(%rsp)
    jae     .Lk4

/* ======== remaining 0..3 values of k ======== */
.Lk_tail:
    movq    24(%rsp), %r10              /* k remaining (0..3) */
    test    %r10, %r10
    jz      .Lcol_next
.Lk1:
    vbroadcastsd (%r11), %ymm4
    vmulpd  %ymm14, %ymm4, %ymm4        /* a = s*V[k,j] */
    add     $8, %r11

    mov     16(%rsp), %rbx              /* U0 = U + k*rows*8 */
    lea     (%rbx,%r13), %rbp
    mov     %rbp, 16(%rsp)              /* U block += rows*8 */

    mov     %rdi, %rax
    mov     %rcx, %r12                  /* i count */
    sub     $4, %r12
    jb      .Lk1_itail
.Lk1_i4:
    vmovupd (%rax), %ymm0
    vmovupd (%rbx), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    add     $32, %rax
    add     $32, %rbx
    sub     $4, %r12
    jae     .Lk1_i4
.Lk1_itail:
    add     $4, %r12
    jz      .Lk1_next
.Lk1_i1:
    vmovsd  (%rax), %xmm0
    vmovsd  (%rbx), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    add     $8, %rax
    add     $8, %rbx
    dec     %r12
    jnz     .Lk1_i1
.Lk1_next:
    dec     %r10
    jnz     .Lk1

.Lcol_next:
    add     %r13, %rdi                  /* P += rows*8  (next column) */
    add     %r14, %rdx                  /* V += inner*8 (next column) */
    dec     %r8
    jnz     .Lcol

    add     $72, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    vzeroupper
    ret
    .size   blend_product, .-blend_product
    .section .note.GNU-stack,"",@progbits
