/* P = s*U*V + t*P
 *
 * void blend_product(double *P, const double *U, double s, const double *V,
 *                    long rows, double t, long cols, long inner)
 *
 *   rdi = P, rsi = U, xmm0 = s, rdx = V, rcx = rows, xmm1 = t,
 *   r8 = cols, r9 = inner
 *
 * Column-major:  P[i + j*rows], U[i + k*rows], V[k + j*inner]
 *
 * Strategy: for every column j, walk the rows in blocks of 8/4/2/1.
 * A block of the destination column is kept in registers (initialised to
 * t*P) while the whole k-loop accumulates s*V[k,j]*U[block,k] into it.
 * Only AVX/AVX2 instructions are used (no FMA, no AVX-512).
 */

    .text
    .globl  blend_product
    .type   blend_product, @function
blend_product:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %r8, %r8                /* cols <= 0 ? */
    jle     .Ldone
    testq   %rcx, %rcx               /* rows <= 0 ? */
    jle     .Ldone
    testq   %r9, %r9                 /* inner <= 0 -> only scale P */
    jle     .Lscale_only

    vbroadcastsd %xmm0, %ymm14       /* s broadcast */
    vbroadcastsd %xmm1, %ymm15       /* t broadcast */

    movq    %rcx, %r12
    shlq    $3, %r12                 /* r12 = rows*8   (column stride of U,P) */
    movq    %r9, %r13
    shlq    $3, %r13                 /* r13 = inner*8  (column stride of V)   */

    movq    %rdi, %r11               /* r11 = &P[0,j]  */
    movq    %rdx, %rbx               /* rbx = &V[0,j]  */
    movq    %r8,  %r14               /* r14 = column counter */

/* ---------------- loop over columns ---------------- */
.Lcol:
    xorq    %rbp, %rbp               /* rbp = byte offset inside column */
    movq    %rcx, %r15               /* r15 = rows left in this column  */

/* ---- blocks of 8 rows ---- */
.Lb8:
    cmpq    $8, %r15
    jl      .Lb4
    vmulpd  (%r11,%rbp), %ymm15, %ymm0
    vmulpd  32(%r11,%rbp), %ymm15, %ymm1
    leaq    (%rsi,%rbp), %rdi        /* &U[block,0] */
    movq    %rbx, %rdx               /* &V[0,j]     */
    movq    %r9,  %rax               /* k counter   */
.Lk8:
    vbroadcastsd (%rdx), %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2     /* alpha = s*V[k,j] */
    vmulpd  (%rdi), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  32(%rdi), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    %r12, %rdi
    addq    $8, %rdx
    decq    %rax
    jnz     .Lk8
    vmovupd %ymm0, (%r11,%rbp)
    vmovupd %ymm1, 32(%r11,%rbp)
    addq    $64, %rbp
    subq    $8, %r15
    jmp     .Lb8

/* ---- block of 4 rows ---- */
.Lb4:
    cmpq    $4, %r15
    jl      .Lb2
    vmulpd  (%r11,%rbp), %ymm15, %ymm0
    leaq    (%rsi,%rbp), %rdi
    movq    %rbx, %rdx
    movq    %r9,  %rax
.Lk4:
    vbroadcastsd (%rdx), %ymm2
    vmulpd  %ymm14, %ymm2, %ymm2
    vmulpd  (%rdi), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    %r12, %rdi
    addq    $8, %rdx
    decq    %rax
    jnz     .Lk4
    vmovupd %ymm0, (%r11,%rbp)
    addq    $32, %rbp
    subq    $4, %r15

/* ---- block of 2 rows ---- */
.Lb2:
    cmpq    $2, %r15
    jl      .Lb1
    vmulpd  (%r11,%rbp), %xmm15, %xmm0
    leaq    (%rsi,%rbp), %rdi
    movq    %rbx, %rdx
    movq    %r9,  %rax
.Lk2:
    vmovddup (%rdx), %xmm2
    vmulpd  %xmm14, %xmm2, %xmm2
    vmulpd  (%rdi), %xmm2, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0
    addq    %r12, %rdi
    addq    $8, %rdx
    decq    %rax
    jnz     .Lk2
    vmovupd %xmm0, (%r11,%rbp)
    addq    $16, %rbp
    subq    $2, %r15

/* ---- single remaining row ---- */
.Lb1:
    testq   %r15, %r15
    jz      .Lnextcol
    vmulsd  (%r11,%rbp), %xmm15, %xmm0
    leaq    (%rsi,%rbp), %rdi
    movq    %rbx, %rdx
    movq    %r9,  %rax
.Lk1:
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm14, %xmm2, %xmm2
    vmulsd  (%rdi), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    addq    %r12, %rdi
    addq    $8, %rdx
    decq    %rax
    jnz     .Lk1
    vmovsd  %xmm0, (%r11,%rbp)

.Lnextcol:
    addq    %r12, %r11               /* next P column */
    addq    %r13, %rbx               /* next V column */
    decq    %r14
    jnz     .Lcol

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

/* ---------------- inner <= 0 : P = t*P ---------------- */
.Lscale_only:
    vbroadcastsd %xmm1, %ymm15
    movq    %rcx, %r12
    shlq    $3, %r12
    movq    %rdi, %r11
    movq    %r8,  %r14
.Lsc_col:
    xorq    %rbp, %rbp
    movq    %rcx, %r15
.Lsc4:
    cmpq    $4, %r15
    jl      .Lsc1
    vmulpd  (%r11,%rbp), %ymm15, %ymm0
    vmovupd %ymm0, (%r11,%rbp)
    addq    $32, %rbp
    subq    $4, %r15
    jmp     .Lsc4
.Lsc1:
    testq   %r15, %r15
    jz      .Lsc_next
    vmulsd  (%r11,%rbp), %xmm15, %xmm0
    vmovsd  %xmm0, (%r11,%rbp)
    addq    $8, %rbp
    decq    %r15
    jmp     .Lsc1
.Lsc_next:
    addq    %r12, %r11
    decq    %r14
    jnz     .Lsc_col
    jmp     .Ldone

    .size   blend_product, .-blend_product
    .section .note.GNU-stack,"",@progbits
