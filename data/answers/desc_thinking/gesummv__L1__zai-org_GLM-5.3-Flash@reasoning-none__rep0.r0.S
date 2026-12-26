/*
 * gesummv.S -- y = alpha*A*x + beta*B*x
 *
 * void gesummv(long n, double alpha, double beta,
 *              const double *A, const double *B,
 *              double *tmp, const double *x, double *y);
 *
 * System V AMD64 register assignment (assigned by argument position):
 *   n -> %rdi   alpha -> %xmm0   beta -> %xmm1
 *   A -> %rsi   B     -> %rdx    tmp  -> %rcx
 *   x -> %r8    y     -> %r9
 *
 * Per row i:
 *   tmp[i] = sum_j A[i][j] * x[j]
 *   y[i]   = alpha * tmp[i] + beta * (sum_j B[i][j] * x[j])
 *
 * Both dot products are computed in one pass with AVX (256-bit, no
 * AVX-512, no FMA): 8 doubles per inner iteration (two 4-wide
 * accumulators per matrix), one extra 4-wide chunk when (n & 4) != 0,
 * and a scalar loop for the remaining (n & 3) elements.  Horizontal
 * reduction is done at the end of each row.
 */

    .text
    .globl  gesummv
    .p2align 4
    .type   gesummv, @function
gesummv:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* ---- constants derived from n ---- */
    mov     %rdi, %r13              /* r13 = n                        */
    mov     %rdi, %r14
    shl     $3, %r14                /* r14 = 8*n = row stride (bytes) */
    mov     %rdi, %r15
    shr     $3, %r15                /* r15 = number of 8-wide chunks  */
    mov     %rdi, %r12
    and     $3, %r12                /* r12 = n & 3 (scalar tail)      */

    /* ---- saved pointers ---- */
    mov     %rsi, %r10              /* r10 = current A row            */
    mov     %rdx, %r11              /* r11 = current B row            */
    mov     %rcx, %rbx              /* rbx = tmp (walks elements)     */
    mov     %r9,  %rbp              /* rbp = y (walks elements)       */
    /* %r8 = x (fixed for all rows) */

    mov     %r13, %rcx              /* rcx = rows remaining           */
    test    %rcx, %rcx
    je      .Ldone

    .p2align 4
.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2     /* accA, even 4-blocks            */
    vxorpd  %ymm3, %ymm3, %ymm3     /* accA, odd 4-blocks             */
    vxorpd  %ymm4, %ymm4, %ymm4     /* accB, even 4-blocks            */
    vxorpd  %ymm5, %ymm5, %ymm5     /* accB, odd 4-blocks             */
    vxorpd  %xmm12, %xmm12, %xmm12  /* scalar tail accumulator (A)    */
    vxorpd  %xmm13, %xmm13, %xmm13  /* scalar tail accumulator (B)    */

    mov     %r10, %rsi              /* walking pointer into A row     */
    mov     %r11, %rdx              /* walking pointer into B row     */
    mov     %r8,  %rdi              /* walking pointer into x         */

    /* ---- main vector loop: 8 doubles per iteration ---- */
    mov     %r15, %rax
    test    %rax, %rax
    je      .Lno8
    .p2align 4
.L8:
    vmovupd (%rdi), %ymm10          /* x[j .. j+3]                    */
    vmulpd  (%rsi), %ymm10, %ymm11  /* A[i][j .. j+3] * x[..]         */
    vaddpd  %ymm11, %ymm2, %ymm2
    vmulpd  (%rdx), %ymm10, %ymm11  /* B[i][j .. j+3] * x[..]         */
    vaddpd  %ymm11, %ymm4, %ymm4

    vmovupd 32(%rdi), %ymm10        /* x[j+4 .. j+7]                  */
    vmulpd  32(%rsi), %ymm10, %ymm11
    vaddpd  %ymm11, %ymm3, %ymm3
    vmulpd  32(%rdx), %ymm10, %ymm11
    vaddpd  %ymm11, %ymm5, %ymm5

    add     $64, %rsi
    add     $64, %rdx
    add     $64, %rdi
    dec     %rax
    jnz     .L8
.Lno8:

    /* ---- one leftover 4-wide chunk (when (n & 4) != 0) ---- */
    test    $4, %r13
    je      .Lno4
    vmovupd (%rdi), %xmm10
    vmulpd  (%rsi), %xmm10, %xmm11
    vaddpd  %xmm11, %xmm2, %xmm2    /* folds into low 128 of accA     */
    vmulpd  (%rdx), %xmm10, %xmm11
    vaddpd  %xmm11, %xmm4, %xmm4    /* folds into low 128 of accB     */
    add     $32, %rsi
    add     $32, %rdx
    add     $32, %rdi
.Lno4:

    /* ---- scalar tail for the remaining (n & 3) elements ---- */
    mov     %r12, %rax
    test    %rax, %rax
    je      .Lnotail
.Ltail:
    vmovsd  (%rdi), %xmm7           /* x[j]                           */
    vmulsd  (%rsi), %xmm7, %xmm7    /* A[i][j] * x[j]                 */
    vaddsd  %xmm7, %xmm12, %xmm12
    vmovsd  (%rdi), %xmm7           /* x[j]                           */
    vmulsd  (%rdx), %xmm7, %xmm7    /* B[i][j] * x[j]                 */
    vaddsd  %xmm7, %xmm13, %xmm13
    add     $8, %rsi
    add     $8, %rdx
    add     $8, %rdi
    dec     %rax
    jnz     .Ltail
.Lnotail:

    /* ---- horizontal reduction (A) ---- */
    vaddpd  %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2     /* [class0 sum, class1 sum]       */
    vhaddpd %xmm2, %xmm2, %xmm2     /* both lanes = vector sum        */
    vaddsd  %xmm12, %xmm2, %xmm2    /* + scalar tail sum              */

    /* ---- horizontal reduction (B) ---- */
    vaddpd  %ymm5, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm7
    vaddpd  %xmm7, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd  %xmm13, %xmm4, %xmm4

    /* ---- tmp[i], y[i] ---- */
    vmovsd  %xmm2, (%rbx)           /* tmp[i] = sum_j A[i][j]*x[j]    */
    vmulsd  %xmm0, %xmm2, %xmm2     /* alpha * tmp[i]                 */
    vmulsd  %xmm1, %xmm4, %xmm4     /* beta * sum_j B[i][j]*x[j]      */
    vaddsd  %xmm4, %xmm2, %xmm2     /* alpha*tmp[i] + beta*sumB       */
    vmovsd  %xmm2, (%rbp)           /* y[i]                           */

    add     %r14, %r10              /* advance to next A row          */
    add     %r14, %r11              /* advance to next B row          */
    add     $8, %rbx                /* next tmp element               */
    add     $8, %rbp                /* next y element                 */
    dec     %rcx
    jnz     .Lrow

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
