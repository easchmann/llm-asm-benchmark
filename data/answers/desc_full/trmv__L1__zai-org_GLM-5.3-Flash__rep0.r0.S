# void trmv(long n, const double *L, const double *x, double *y)
#
# For each row i (0-based), computes:
#     y[i] = sum_{j=0..i} L[i][j] * x[j]
# where L[i][j] is at L[i*n + j] (row-major), and only elements with
# j <= i are used.
#
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses AVX (256-bit floating point). No calls, no AVX-512.

    .text
    .globl  trmv
    .p2align 4
trmv:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    mov     %rdi, %rbx          /* rbx = n                    */
    mov     %rdx, %r12          /* r12 = x                    */
    mov     %rcx, %r13          /* r13 = y                    */
    /*      %rsi = L base    */

    xor     %r14d, %r14d        /* r14 = i = 0                */

.Louter:
    /* r8 = pointer to start of row i: L + i*n */
    mov     %r14, %rax
    imul    %rbx, %rax
    lea     (%rsi, %rax, 8), %r8

    mov     %r14, %r10
    inc     %r10                /* r10 = count = i + 1 elements */

    /* zero the vector accumulators */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    mov     %r12, %r9           /* r9 = x pointer for this row */

    /* ---- main loop: 16 doubles (4 x 4-wide) per iteration ---- */
    mov     %r10, %rax
    shr     $4, %rax
    test    %rax, %rax
    jz      .Lafter16

.Lloop16:
    vmovupd (%r8), %ymm4
    vmulpd  (%r9), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%r8), %ymm4
    vmulpd  32(%r9), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%r8), %ymm4
    vmulpd  64(%r9), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%r8), %ymm4
    vmulpd  96(%r9), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    add     $128, %r8
    add     $128, %r9
    dec     %rax
    jnz     .Lloop16

.Lafter16:
    /* ---- remainder: process 4 doubles at a time ---- */
    mov     %r10, %rax
    and     $15, %rax           /* rax = leftover after 16-blocks */
    mov     %rax, %r10
    shr     $2, %r10
    test    %r10, %r10
    jz      .Lscalar

.Lloop4:
    vmovupd (%r8), %ymm4
    vmulpd  (%r9), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $32, %r8
    add     $32, %r9
    dec     %r10
    jnz     .Lloop4

    /* ---- final remainder: scalar doubles ---- */
.Lscalar:
    and     $3, %rax
    test    %rax, %rax
    jz      .Lhsum

.Lloop1:
    vmovsd  (%r8), %xmm4
    vmulsd  (%r9), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0    /* touches only low lane: correct */
    add     $8, %r8
    add     $8, %r9
    dec     %rax
    jnz     .Lloop1

    /* ---- horizontal sum of accumulator lanes ---- */
.Lhsum:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0    /* [a0+a2, a1+a3] */
    vunpckhpd %xmm0, %xmm0, %xmm4  /* [a1+a3, a1+a3] */
    vaddsd  %xmm4, %xmm0, %xmm0    /* total sum in xmm0 low lane */

    /* y[i] = result */
    mov     %r14, %rax
    shl     $3, %rax              /* i * 8 */
    vmovsd  %xmm0, (%r13, %rax)

    inc     %r14
    cmp     %rbx, %r14
    jb      .Louter

    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   trmv, . - trmv
