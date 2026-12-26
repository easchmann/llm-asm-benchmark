/* call-id: 082805
 *
 * void blend_product(double *P, const double *U, double s, const double *V,
 *                    long rows, double t, long cols, long inner)
 *
 *   P = s*U*V + t*P      (all matrices column-major)
 *
 * Arguments (System V AMD64):
 *   rdi  = P
 *   rsi  = U
 *   xmm0 = s
 *   rdx  = V
 *   rcx  = rows
 *   xmm1 = t
 *   r8   = cols
 *   r9   = inner
 *
 * Strategy: one column of P at a time.  For each column we walk the rows in
 * blocks of 16 / 8 / 4 / 1, keeping the dot-product accumulators in registers
 * while looping over the "inner" dimension.  Only SSE2/AVX/AVX2 instructions
 * are used (no FMA, no AVX-512).
 */

    .text
    .globl  blend_product
    .type   blend_product,@function

blend_product:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %r8, %r8                /* cols  <= 0 ? */
    jle     .Ldone
    test    %rcx, %rcx              /* rows  <= 0 ? */
    jle     .Ldone
    test    %r9, %r9                /* inner <= 0 ? */
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm15      /* s in all lanes */
    vbroadcastsd %xmm1, %ymm14      /* t in all lanes */

    mov     %rcx, %r10
    shl     $3, %r10                /* r10 = rows*8  (column stride of U and P) */
    mov     %r9, %r11
    shl     $3, %r11                /* r11 = inner*8 (column stride of V)       */

/* ---------------------------------------------------------------- column loop */
.Lcolumn:
    mov     %rcx, %rbx              /* rows remaining in this column */
    mov     %rdi, %r12              /* P pointer inside column       */
    mov     %rsi, %r13              /* U pointer (row offset, col 0) */

/* ------------------------------------------------------------- 16 rows block */
.Lblk16:
    cmp     $16, %rbx
    jl      .Lblk8

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    mov     %r13, %rax              /* U + i*8                      */
    mov     %rdx, %r15              /* V column base                */
    mov     %r9,  %r14              /* k counter = inner            */
.Lk16:
    vbroadcastsd (%r15), %ymm4
    vmulpd  (%rax),   %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  32(%rax), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    vmulpd  64(%rax), %ymm4, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vmulpd  96(%rax), %ymm4, %ymm8
    vaddpd  %ymm8, %ymm3, %ymm3
    add     %r10, %rax
    add     $8, %r15
    dec     %r14
    jnz     .Lk16

    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  (%r12), %ymm14, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r12)

    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  32(%r12), %ymm14, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd %ymm1, 32(%r12)

    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  64(%r12), %ymm14, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmovupd %ymm2, 64(%r12)

    vmulpd  %ymm15, %ymm3, %ymm3
    vmulpd  96(%r12), %ymm14, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    vmovupd %ymm3, 96(%r12)

    add     $128, %r12
    add     $128, %r13
    sub     $16, %rbx
    jmp     .Lblk16

/* -------------------------------------------------------------- 8 rows block */
.Lblk8:
    cmp     $8, %rbx
    jl      .Lblk4

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    mov     %r13, %rax
    mov     %rdx, %r15
    mov     %r9,  %r14
.Lk8:
    vbroadcastsd (%r15), %ymm4
    vmulpd  (%rax),   %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmulpd  32(%rax), %ymm4, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1
    add     %r10, %rax
    add     $8, %r15
    dec     %r14
    jnz     .Lk8

    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  (%r12), %ymm14, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r12)

    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  32(%r12), %ymm14, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd %ymm1, 32(%r12)

    add     $64, %r12
    add     $64, %r13
    sub     $8, %rbx
    jmp     .Lblk8

/* -------------------------------------------------------------- 4 rows block */
.Lblk4:
    cmp     $4, %rbx
    jl      .Lblk1

    vxorpd  %ymm0, %ymm0, %ymm0

    mov     %r13, %rax
    mov     %rdx, %r15
    mov     %r9,  %r14
.Lk4:
    vbroadcastsd (%r15), %ymm4
    vmulpd  (%rax), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    add     %r10, %rax
    add     $8, %r15
    dec     %r14
    jnz     .Lk4

    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  (%r12), %ymm14, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r12)

    add     $32, %r12
    add     $32, %r13
    sub     $4, %rbx
    jmp     .Lblk4

/* ------------------------------------------------------- remaining 1..3 rows */
.Lblk1:
    test    %rbx, %rbx
    jle     .Lnextcol

    vxorpd  %xmm0, %xmm0, %xmm0

    mov     %r13, %rax
    mov     %rdx, %r15
    mov     %r9,  %r14
.Lk1:
    vmovsd  (%r15), %xmm4
    vmulsd  (%rax), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    add     %r10, %rax
    add     $8, %r15
    dec     %r14
    jnz     .Lk1

    vmulsd  %xmm15, %xmm0, %xmm0
    vmulsd  (%r12), %xmm14, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12)

    add     $8, %r12
    add     $8, %r13
    dec     %rbx
    jmp     .Lblk1

/* ---------------------------------------------------------- next column of P */
.Lnextcol:
    add     %r10, %rdi              /* P += rows   */
    add     %r11, %rdx              /* V += inner  */
    dec     %r8
    jnz     .Lcolumn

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
