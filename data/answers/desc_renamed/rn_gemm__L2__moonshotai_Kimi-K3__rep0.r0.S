/* blend_product: P = s * U * V + t * P  (column-major)
 *
 * void blend_product(double *P, const double *U, double s, const double *V,
 *                    long rows, double t, long cols, long inner)
 *
 * System V AMD64:
 *   rdi = P, rsi = U, xmm0 = s, rdx = V,
 *   rcx = rows, xmm1 = t, r8 = cols, r9 = inner
 *
 * Element (i, j) of a matrix with r rows is at index j*r + i.
 *
 * Loop order: for each column j of P (and V), for each block of 4 rows i,
 * accumulate sum_k U(i,k)*V(k,j) in registers, then merge with P once.
 * Vectorized over the row dimension with AVX2/FMA; scalar tail for rows%4.
 */
    .text
    .p2align 4
    .globl  blend_product
    .type   blend_product, @function
blend_product:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rcx, %r12
    shl     $3, %r12              /* r12 = rows*8  (U/P column stride) */
    mov     %r9, %r13
    shl     $3, %r13              /* r13 = inner*8 (V column stride)   */
    mov     %r8, %rax
    imul    %rcx, %rax            /* rax = cols*rows */
    lea     (%rdi,%rax,8), %r9    /* r9  = end of P  */
    mov     %rcx, %rbx
    and     $-4, %rbx             /* rbx = rows rounded down to mult of 4 */
    mov     %rdi, %r11            /* r11 = current P column */
    mov     %rdx, %r14            /* r14 = current V column */
    vbroadcastsd %xmm0, %ymm4     /* ymm4 = s in all lanes */
    vbroadcastsd %xmm1, %ymm5     /* ymm5 = t in all lanes */

.Lcol_loop:
    cmp     %r9, %r11
    jae     .Ldone
    lea     (%r14,%r13), %r8      /* r8 = end of current V column */
    xor     %r15, %r15            /* i = 0 */

    /* ---- vector part: 4 rows at a time ---- */
.Lvec_i:
    cmp     %rbx, %r15
    jae     .Lscal_i
    vxorpd  %ymm2, %ymm2, %ymm2   /* accumulator */
    lea     (%rsi,%r15,8), %rax   /* rax = &U(i,0) */
    mov     %r14, %r10            /* r10 = &V(0,j) */
.Lk_vec:
    vbroadcastsd (%r10), %ymm3    /* V(k,j) */
    vmovupd (%rax), %ymm6         /* U(i..i+3, k) */
    vfmadd231pd %ymm6, %ymm3, %ymm2
    add     %r12, %rax            /* next row of U column k -> k+1 */
    add     $8, %r10
    cmp     %r8, %r10
    jb      .Lk_vec
    vmovupd (%r11,%r15,8), %ymm7  /* old P(i..i+3, j) */
    vmulpd  %ymm5, %ymm7, %ymm7   /* t * P */
    vfmadd231pd %ymm2, %ymm4, %ymm7  /* + s * (U V) */
    vmovupd %ymm7, (%r11,%r15,8)
    add     $4, %r15
    jmp     .Lvec_i

    /* ---- scalar tail: rows % 4 remaining rows ---- */
.Lscal_i:
    cmp     %rcx, %r15
    jae     .Lnext_col
    vxorpd  %xmm2, %xmm2, %xmm2
    lea     (%rsi,%r15,8), %rax
    mov     %r14, %r10
.Lk_scal:
    vmovsd  (%rax), %xmm6
    vmulsd  (%r10), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2
    add     %r12, %rax
    add     $8, %r10
    cmp     %r8, %r10
    jb      .Lk_scal
    vmovsd  (%r11,%r15,8), %xmm7
    vmulsd  %xmm1, %xmm7, %xmm7   /* t * P(i,j) */
    vmulsd  %xmm0, %xmm2, %xmm2   /* s * sum */
    vaddsd  %xmm2, %xmm7, %xmm7
    vmovsd  %xmm7, (%r11,%r15,8)
    add     $1, %r15
    jmp     .Lscal_i

.Lnext_col:
    add     %r12, %r11            /* P += one column (rows doubles) */
    add     %r13, %r14            /* V += one column (inner doubles) */
    jmp     .Lcol_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   blend_product, .-blend_product

    .section .note.GNU-stack,"",@progbits
