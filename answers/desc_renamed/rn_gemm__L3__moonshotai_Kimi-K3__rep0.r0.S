/* blend_product:
 *   void blend_product(double *P, const double *U, double s, const double *V,
 *                      long rows, double t, long cols, long inner)
 *
 *   Computes  P = t*P + s * U*V  (all matrices column-major).
 *
 * System V ABI:
 *   rdi = P, rsi = U, xmm0 = s, rdx = V,
 *   rcx = rows, xmm1 = t, r8 = cols, r9 = inner
 */
    .text
    .globl  blend_product
    .type   blend_product, @function
blend_product:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    vbroadcastsd %xmm0, %ymm5        /* ymm5 = s in all lanes */
    vbroadcastsd %xmm1, %ymm4        /* ymm4 = t in all lanes */

    mov     %rdi, %rbx               /* rbx = &P(0, j)           */
    mov     %rdx, %r11               /* r11 = &V(0, j)           */
    mov     %rcx, %r14
    and     $-16, %r14               /* limit for 16-wide blocks */
    mov     %rcx, %r15
    and     $-4, %r15                /* limit for 4-wide blocks  */
    xor     %r10, %r10               /* j = 0                    */

/* ---------------- loop over columns j ---------------- */
.j_loop:
    cmp     %r8, %r10
    jge     .done

    xor     %r12, %r12               /* i = 0 */

/* ---------- 16 rows at a time (4 ymm accumulators) ---------- */
.b16_loop:
    cmp     %r14, %r12
    jge     .b4_loop

    vxorpd  %ymm0, %ymm0, %ymm0      /* acc for rows i+ 0.. 3   */
    vxorpd  %ymm1, %ymm1, %ymm1      /* acc for rows i+ 4.. 7   */
    vxorpd  %ymm2, %ymm2, %ymm2      /* acc for rows i+ 8..11   */
    vxorpd  %ymm3, %ymm3, %ymm3      /* acc for rows i+12..15   */
    lea     (%rsi,%r12,8), %r13      /* r13 = &U(i, k)          */
    xor     %rax, %rax               /* k = 0                   */
.k16:
    vbroadcastsd (%r11,%rax,8), %ymm6    /* V(k, j) broadcast   */
    vmulpd  (%r13),      %ymm6, %ymm7
    vaddpd  %ymm7, %ymm0, %ymm0
    vmulpd  32(%r13),    %ymm6, %ymm7
    vaddpd  %ymm7, %ymm1, %ymm1
    vmulpd  64(%r13),    %ymm6, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmulpd  96(%r13),    %ymm6, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    lea     (%r13,%rcx,8), %r13      /* next row of U-column k */
    inc     %rax
    cmp     %r9, %rax
    jl      .k16

    /* P(i..i+15, j) = t*P(i..i+15, j) + s*acc */
    vmulpd  %ymm0, %ymm5, %ymm6
    vmulpd  (%rbx,%r12,8), %ymm4, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rbx,%r12,8)

    vmulpd  %ymm1, %ymm5, %ymm6
    vmulpd  32(%rbx,%r12,8), %ymm4, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, 32(%rbx,%r12,8)

    vmulpd  %ymm2, %ymm5, %ymm6
    vmulpd  64(%rbx,%r12,8), %ymm4, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, 64(%rbx,%r12,8)

    vmulpd  %ymm3, %ymm5, %ymm6
    vmulpd  96(%rbx,%r12,8), %ymm4, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, 96(%rbx,%r12,8)

    add     $16, %r12
    jmp     .b16_loop

/* ---------- 4 rows at a time (1 ymm accumulator) ---------- */
.b4_loop:
    cmp     %r15, %r12
    jge     .scalar_loop

    vxorpd  %ymm0, %ymm0, %ymm0
    lea     (%rsi,%r12,8), %r13
    xor     %rax, %rax
.k4:
    vbroadcastsd (%r11,%rax,8), %ymm6
    vmulpd  (%r13), %ymm6, %ymm7
    vaddpd  %ymm7, %ymm0, %ymm0
    lea     (%r13,%rcx,8), %r13
    inc     %rax
    cmp     %r9, %rax
    jl      .k4

    vmulpd  %ymm0, %ymm5, %ymm6
    vmulpd  (%rbx,%r12,8), %ymm4, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rbx,%r12,8)

    add     $4, %r12
    jmp     .b4_loop

/* ---------- remaining rows one at a time ---------- */
.scalar_loop:
    cmp     %rcx, %r12
    jge     .next_col

    vxorpd  %xmm0, %xmm0, %xmm0      /* partial sum 0 */
    vxorpd  %xmm2, %xmm2, %xmm2      /* partial sum 1 */
    mov     %r9, %rdx
    and     $-2, %rdx                /* inner rounded down to even */
    lea     (%rsi,%r12,8), %r13
    xor     %rax, %rax
.sk2:                                /* two k's per iteration */
    cmp     %rdx, %rax
    jge     .sk1
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  (%r13), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    lea     (%r13,%rcx,8), %r13
    vmovsd  8(%r11,%rax,8), %xmm1
    vmulsd  (%r13), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    lea     (%r13,%rcx,8), %r13
    add     $2, %rax
    jmp     .sk2
.sk1:                                /* odd trailing k, if any */
    cmp     %r9, %rax
    jge     .scombine
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  (%r13), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
.scombine:
    vaddsd  %xmm2, %xmm0, %xmm0      /* full dot product */
    vmulsd  %xmm5, %xmm0, %xmm1      /* s * (U row i . V col j) */
    vmulsd  (%rbx,%r12,8), %xmm4, %xmm0  /* t * P(i, j) */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx,%r12,8)

    inc     %r12
    jmp     .scalar_loop

.next_col:
    lea     (%rbx,%rcx,8), %rbx      /* advance to next P column */
    lea     (%r11,%r9,8), %r11       /* advance to next V column */
    inc     %r10
    jmp     .j_loop

.done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    vzeroupper
    ret
    .size   blend_product, .-blend_product
