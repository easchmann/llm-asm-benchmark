/* ----------------------------------------------------------------------------
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * Computes:
 *     for i,j:  x1[i] += A[i*n+j] * y_1[j];
 *     for i,j:  x2[i] += A[j*n+i] * y_2[j];
 *
 * Every element is accumulated in exactly the reference's ascending-j order
 * using plain mul/add (vfmadd is deliberately avoided: FMA rounds A*y+x in
 * one step, the C code rounds twice).  The only reorderings used do not
 * change the per-element order of operations:
 *   - Phase 1: 4 consecutive rows are processed together, each row keeping
 *     its own accumulator; every row still sees its products/adds for
 *     j = 0 .. n-1 in order.
 *   - Phase 2: j is the outer loop (i inner) so each x2[i] is updated in
 *     ascending j, while the inner i-loop is vectorized 4 doubles at a
 *     time and walks row j of A contiguously (fixes the column-wise stride).
 *
 * System V AMD64: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A.  Leaf.
 * ------------------------------------------------------------------------- */
    .text
    .globl  mvt
    .type   mvt, @function
    .p2align 5
mvt:
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r10
    shl     $3, %r10            /* r10 = 8*n : row stride of A in bytes   */
    mov     %rsi, %r15          /* r15 = running &x1[..]                  */
    mov     %r9,  %r11          /* r11 = current row base inside A        */

/* ============================ Phase 1 : x1 ================================ */
    mov     %r10, %rax
    shr     $3, %rax            /* n                                      */
    shr     $2, %rax            /* number of full groups of 4 rows        */
    test    %rax, %rax
    je      .Ltail_rows
.p2align 4
.Lrow_blk:
    vmovsd  (%r15), %xmm0       /* acc row i   = x1[i]                    */
    vmovsd  8(%r15), %xmm1      /* acc row i+1 = x1[i+1]                  */
    vmovsd  16(%r15), %xmm2     /* acc row i+2 = x1[i+2]                  */
    vmovsd  24(%r15), %xmm3     /* acc row i+3 = x1[i+3]                  */
    lea     (%r11,%r10), %r12   /* r12 = row i+1                          */
    lea     (%r12,%r10), %r13   /* r13 = row i+2                          */
    lea     (%r13,%r10), %r14   /* r14 = row i+3                          */
    mov     %rcx, %rsi          /* y pointer = &y_1[0]                    */
    mov     %r10, %rdi
    shr     $3, %rdi            /* j = n                                  */
.p2align 4
.Lblk_in:
    vmovsd  (%rsi), %xmm4       /* y_1[j], shared by the 4 rows           */
    vmulsd  (%r11), %xmm4, %xmm5    /* products A[i..i+3][j] * y_1[j]     */
    vmulsd  (%r12), %xmm4, %xmm6
    vmulsd  (%r13), %xmm4, %xmm7
    vmulsd  (%r14), %xmm4, %xmm8
    vaddsd  %xmm5, %xmm0, %xmm0     /* acc += product, per-row sequential */
    vaddsd  %xmm6, %xmm1, %xmm1
    vaddsd  %xmm7, %xmm2, %xmm2
    vaddsd  %xmm8, %xmm3, %xmm3
    add     $8, %rsi
    add     $8, %r11
    add     $8, %r12
    add     $8, %r13
    add     $8, %r14
    dec     %rdi
    jne     .Lblk_in
    vmovsd  %xmm0, (%r15)
    vmovsd  %xmm1, 8(%r15)
    vmovsd  %xmm2, 16(%r15)
    vmovsd  %xmm3, 24(%r15)
    add     $32, %r15
    mov     %r14, %r11          /* r14 ends at row i+4 = next group head  */
    dec     %rax
    jne     .Lrow_blk

    /* remaining rows (n & 3), plain sequential accumulation              */
.Ltail_rows:
    mov     %r10, %rax
    shr     $3, %rax
    and     $3, %rax
    test    %rax, %rax
    je      .Lphase2
.Lt_row:
    vmovsd  (%r15), %xmm0       /* acc = x1[i]                            */
    mov     %rcx, %rsi          /* y = &y_1[0]                            */
    mov     %r10, %rdi
    shr     $3, %rdi            /* j = n                                  */
.p2align 4
.Lt_in:
    vmovsd  (%rsi), %xmm4
    vmulsd  (%r11), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    add     $8, %rsi
    add     $8, %r11
    dec     %rdi
    jne     .Lt_in
    vmovsd  %xmm0, (%r15)
    add     $8, %r15
    dec     %rax
    jne     .Lt_row

/* ============================ Phase 2 : x2 ================================
 * r11 advances by one row (8*n bytes) per outer iteration: 32*(n/4) bytes
 * in the vector loop plus 8*(n%4) in the scalar tail, so it is always at
 * row j+1 afterwards.                                                     */
.Lphase2:
    mov     %r10, %rax
    shr     $3, %rax            /* n                                      */
    mov     %rax, %r13
    shr     $2, %r13            /* r13 = vector iterations = n/4          */
    and     $3, %rax
    mov     %rax, %r14          /* r14 = scalar tail      = n%4          */
    mov     %r9, %r11           /* r11 = row j of A                       */
    mov     %r10, %rdi
    shr     $3, %rdi            /* rdi = n                                */
    test    %rdi, %rdi
    je      .Ldone              /* defensive; spec guarantees n >= 1      */
.p2align 4
.Lj_loop:
    vbroadcastsd (%r8), %ymm0   /* all lanes = y_2[j]                     */
    mov     %rdx, %r12          /* r12 = &x2[0]                           */
    mov     %r13, %rax
    test    %rax, %rax
    je      .Lj_tail
.p2align 4
.Lj_vec:
    vmulpd  (%r11), %ymm0, %ymm1    /* products A[j][i..i+3] * y_2[j]     */
    vmovupd (%r12), %ymm2           /* x2[i..i+3]                         */
    vaddpd  %ymm1, %ymm2, %ymm2     /* x2 + products (x2 first operand)   */
    vmovupd %ymm2, (%r12)
    add     $32, %r11
    add     $32, %r12
    dec     %rax
    jne     .Lj_vec
.Lj_tail:
    mov     %r14, %rax
    test    %rax, %rax
    je      .Lj_next
.p2align 4
.Lj_sc:
    vmovsd  (%r11), %xmm1           /* A[j*n+i]                           */
    vmulsd  %xmm0, %xmm1, %xmm1     /* * y_2[j] (lane 0 of ymm0)          */
    vmovsd  (%r12), %xmm2           /* x2[i]                              */
    vaddsd  %xmm1, %xmm2, %xmm2     /* x2[i] + product                    */
    vmovsd  %xmm2, (%r12)
    add     $8, %r11
    add     $8, %r12
    dec     %rax
    jne     .Lj_sc
.Lj_next:
    add     $8, %r8                 /* advance y_2                        */
    dec     %rdi
    jne     .Lj_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret

    .size   mvt, .-mvt
