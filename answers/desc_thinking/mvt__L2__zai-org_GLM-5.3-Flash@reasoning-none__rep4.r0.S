/*
 * mvt(long n, double *x1, double *x2, const double *y_1,
 *     const double *y_2, const double *A)
 *
 *   x1 = x1 + A*y_1     (row dot products, row-major friendly)
 *   x2 = x2 + A^T*y_2   (streamed once per row of A: x2[j] += A[i][j]*y_2[i])
 *
 * A is n x n row-major:  A[i][j] = A[i*n + j].
 * x1, x2 are in/out: results are added to their initial values.
 *
 * System V AMD64 arguments:
 *   %rdi = n   %rsi = x1   %rdx = x2   %rcx = y_1   %r8 = y_2   %r9 = A
 *
 * Uses only AVX (256-bit).  No AVX-512, no external calls.
 */

    .text
    .globl  mvt
    .type   mvt, @function

    .p2align 4
mvt:
    /* callee-saved registers used below */
    push    %rbp
    push    %rbx
    push    %r12
    push    %r14

    mov     %r9,  %rbp              /* save base of A  */
    mov     %rdx, %rbx              /* save base of x2 */

    mov     %rdi, %r12
    shl     $3,   %r12              /* %r12 = n*8    : A row stride in bytes     */
    mov     %rdi, %r14
    and     $-4,  %r14              /* %r14 = n & ~3 : element count of AVX part */

/* -------------------------------------------------------------------------
 * x1 += A * y_1 :  for each row i,  x1[i] += A[i,:] . y_1
 * ------------------------------------------------------------------------- */
    mov     %rdi, %r10              /* row counter */

.Lrow1:
    vxorpd  %ymm0, %ymm0, %ymm0     /* dot-product accumulator, strip 0 */
    vxorpd  %ymm4, %ymm4, %ymm4     /* dot-product accumulator, strip 1 */
    xor     %eax, %eax              /* j = 0 */

    .p2align 4
.Lvec1:
    cmp     %r14, %rax
    jae     .Lsca1
    vmovupd (%rcx,%rax,8), %ymm2          /* y_1[j..j+3]          */
    vmulpd  (%r9,%rax,8),  %ymm2, %ymm2   /* * A[i][j..j+3]       */
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $4, %rax
    cmp     %r14, %rax
    jae     .Lsca1
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  (%r9,%rax,8),  %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    add     $4, %rax
    jmp     .Lvec1

.Lsca1:                                 /* scalar tail for the last n mod 4 elements */
    vxorpd  %xmm3, %xmm3, %xmm3
.Lsloop1:
    cmp     %rdi, %rax
    jae     .Lhor1
    vmovsd  (%rcx,%rax,8), %xmm2          /* y_1[j]        */
    vmulsd  (%r9,%rax,8),  %xmm2, %xmm2   /* * A[i][j]     */
    vaddsd  %xmm2, %xmm3, %xmm3
    inc     %rax
    jmp     .Lsloop1

.Lhor1:                                 /* reduce accumulators and update x1[i] */
    vaddpd       %ymm4, %ymm0, %ymm0     /* merge the two strips      */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd       %xmm0, %xmm1, %xmm1     /* lanes: (c0+c2, c1+c3)     */
    vhaddpd      %xmm1, %xmm1, %xmm1     /* full sum in low quadword  */
    vaddsd       %xmm3, %xmm1, %xmm1     /* + scalar tail             */
    vaddsd       (%rsi), %xmm1, %xmm1    /* + x1[i]                   */
    vmovsd       %xmm1, (%rsi)

    add     $8,   %rsi              /* next x1 element */
    add     %r12, %r9               /* next A row      */
    dec     %r10
    jnz     .Lrow1

/* -------------------------------------------------------------------------
 * x2 += A^T * y_2 :  for each row i,  x2[j] += A[i][j] * y_2[i]
 * Row-major friendly formulation: A is streamed once, broadcasted scalar.
 * ------------------------------------------------------------------------- */
    mov     %rdi, %r10
    mov     %rbp, %r9               /* restart A at its base */

.Lrow2:
    vbroadcastsd (%r8), %ymm1        /* y_2[i] in every lane */
    mov     %rbx, %rdx               /* x2 back to its base  */
    xor     %eax, %eax

    .p2align 4
.Lvec2:
    cmp     %r14, %rax
    jae     .Lsca2
    vmulpd  (%r9,%rax,8),  %ymm1, %ymm2   /* A[i][j..j+3] * y_2[i] */
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm3   /* + x2[j..j+3]          */
    vmovupd %ymm3, (%rdx,%rax,8)
    add     $4, %rax
    cmp     %r14, %rax
    jae     .Lsca2
    vmulpd  (%r9,%rax,8),  %ymm1, %ymm2
    vaddpd  (%rdx,%rax,8), %ymm2, %ymm3
    vmovupd %ymm3, (%rdx,%rax,8)
    add     $4, %rax
    jmp     .Lvec2

.Lsca2:                                 /* scalar tail */
    cmp     %rdi, %rax
    jae     .Lnext2
    vmulsd  (%r9,%rax,8),  %xmm1, %xmm2   /* y_2[i] * A[i][j] */
    vaddsd  (%rdx,%rax,8), %xmm2, %xmm3   /* + x2[j]          */
    vmovsd  %xmm3, (%rdx,%rax,8)
    inc     %rax
    jmp     .Lsca2

.Lnext2:
    add     %r12, %r9               /* next A row       */
    add     $8,   %r8               /* next y_2 element */
    dec     %r10
    jnz     .Lrow2

.Ldone:
    vzeroupper
    pop     %r14
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
