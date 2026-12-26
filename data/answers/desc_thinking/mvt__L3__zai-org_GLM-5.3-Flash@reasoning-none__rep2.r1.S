/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * Computes:
 *   x1[i] += sum_j A[i*n + j] * y_1[j]      (x1 += A    * y_1)
 *   x2[i] += sum_j A[j*n + i] * y_2[j]      (x2 += A^T  * y_2)
 *
 * A is n x n, row-major, n >= 1, arrays do not overlap.
 * Entry state (System V AMD64, GNU as, AT&T syntax):
 *   rdi = n   rsi = x1   rdx = x2   rcx = y_1   r8 = y_2   r9 = A
 *
 * Strategy: keep every memory access sequential.
 *   Pass 1: for each row i of A, dot product with y_1 (8-double AVX loop
 *           with two accumulators, then a 4-double loop, then scalar tail),
 *           add to x1[i].
 *   Pass 2: for each j, scale row j of A by y_2[j] and axpy it into x2
 *           (so the transposed access runs down columns of A^T).
 *
 * Bug fixed versus previous version: VEX.128 instructions that write an
 * XMM register also zero the upper 128 bits of the corresponding YMM
 * register.  The pass-1 scalar tail used to accumulate with vaddsd into
 * xmm0, wiping lanes 2/3 of the vector accumulator whenever the tail ran
 * (e.g. n = 7, 13).  The tail now accumulates into a dedicated scalar
 * register (xmm4), merged after the horizontal reduction.
 */

    .text
    .globl  mvt
    .type   mvt, @function
    .p2align 4
mvt:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx              /* rbx = n                                  */
    mov     %rdi, %r12
    shl     $3, %r12                /* r12 = n*8 : row stride of A in bytes     */

    /* Region end offsets, relative to a row base:
       rbp = 8*(n & ~3) : end of the 4-double (32 byte) part
       r15 = 8*(n & ~7) : end of the 8-double (64 byte) part
       (indeed 8*x & ~63 == 8*(x & ~7))                                      */
    mov     %rdi, %rbp
    and     $-4, %rbp
    shl     $3, %rbp
    mov     %rbp, %r15
    and     $-64, %r15

    mov     %rcx, %r14              /* r14 = y_1                                */
    mov     %r9,  %r13              /* r13 = row base of A for pass 1           */

    test    %rbx, %rbx              /* defensive (n >= 1 per contract)          */
    jz      .Ldone

/* ------------------------------------------------------------------
 * Pass 1: x1[i] += dot(row i of A, y_1)
 * ------------------------------------------------------------------ */
    .p2align 4
.Louter1:
    mov     %r13, %rax              /* rax walks row i of A                     */
    mov     %r14, %r10              /* r10 walks y_1                            */
    vxorpd  %xmm0, %xmm0, %xmm0     /* vector accumulator (full ymm0)           */
    vxorpd  %xmm3, %xmm3, %xmm3     /* second vector accumulator                */
    vxorpd  %xmm4, %xmm4, %xmm4     /* scalar accumulator for the tail          */
    lea     (%r13, %r15), %r11      /* r11 = end of the 8-double region         */
    cmp     %r11, %rax
    jae     .Lmid1
.Lwide1:
    vmovupd (%rax), %ymm1           /* A[i][j   .. j+3]                         */
    vmulpd  (%r10), %ymm1, %ymm1    /*   * y_1[j   .. j+3]                      */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 32(%rax), %ymm2         /* A[i][j+4 .. j+7]                         */
    vmulpd  32(%r10), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    add     $64, %rax
    add     $64, %r10
    cmp     %r11, %rax
    jb      .Lwide1
.Lmid1:
    lea     (%r13, %rbp), %r11      /* end of the 4-double part                 */
    cmp     %r11, %rax
    jae     .Ltail1
.Lmidl1:
    vmovupd (%rax), %ymm1
    vmulpd  (%r10), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $32, %rax
    add     $32, %r10
    cmp     %r11, %rax
    jb      .Lmidl1
.Ltail1:
    lea     (%r13, %r12), %r11      /* end of the row                           */
    cmp     %r11, %rax
    jae     .Lstore1
.Ltaill1:
    vmovsd  (%rax), %xmm1           /* A[i][j]                                  */
    vmulsd  (%r10), %xmm1, %xmm1    /* * y_1[j]                                 */
    vaddsd  %xmm1, %xmm4, %xmm4     /* accumulate in xmm4 only: a VEX.128 write
                                       to xmm0 would zero ymm0[255:128] and
                                       destroy lanes 2/3 of the vector sums     */
    add     $8, %rax
    add     $8, %r10
    cmp     %r11, %rax
    jb      .Ltaill1
.Lstore1:
    vaddpd  %ymm3, %ymm0, %ymm0     /* merge the two vector accumulators        */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     /* [a0+a2, a1+a3]                           */
    vhaddpd %xmm0, %xmm0, %xmm0     /* lane 0 holds the vector-part total       */
    vaddsd  %xmm4, %xmm0, %xmm0     /* + scalar-tail partial sum                */
    vaddsd  (%rsi), %xmm0, %xmm1    /* + original x1[i]                         */
    vmovsd  %xmm1, (%rsi)
    add     $8, %rsi                /* next element of x1                       */
    add     %r12, %r13              /* next row of A                            */
    dec     %rdi
    jnz     .Louter1

/* ------------------------------------------------------------------
 * Pass 2: for each j:  x2[i] += A[j*n + i] * y_2[j]   (axpy form)
 * (the tail here only reads xmm0, so no upper-lane state is at risk)
 * ------------------------------------------------------------------ */
    mov     %rbx, %rdi              /* loop counter: n iterations               */
    .p2align 4
.Louter2:
    vbroadcastsd (%r8), %ymm0       /* all lanes = y_2[j]                       */
    mov     %r9, %rax               /* rax walks row j of A                     */
    mov     %rdx, %r10              /* r10 walks x2                             */
    lea     (%r9, %r15), %r11       /* end of the 8-double region               */
    cmp     %r11, %rax
    jae     .Lmid2
.Lwide2:
    vmulpd  (%rax), %ymm0, %ymm2    /* A[j][i   .. i+3] * y_2[j]                */
    vmulpd  32(%rax), %ymm0, %ymm3  /* A[j][i+4 .. i+7] * y_2[j]                */
    vaddpd  (%r10), %ymm2, %ymm2    /* + x2[i   .. i+3]                         */
    vaddpd  32(%r10), %ymm3, %ymm3
    vmovupd %ymm2, (%r10)
    vmovupd %ymm3, 32(%r10)
    add     $64, %rax
    add     $64, %r10
    cmp     %r11, %rax
    jb      .Lwide2
.Lmid2:
    lea     (%r9, %rbp), %r11       /* end of the 4-double part                 */
    cmp     %r11, %rax
    jae     .Ltail2
.Lmidl2:
    vmulpd  (%rax), %ymm0, %ymm2
    vaddpd  (%r10), %ymm2, %ymm2
    vmovupd %ymm2, (%r10)
    add     $32, %rax
    add     $32, %r10
    cmp     %r11, %rax
    jb      .Lmidl2
.Ltail2:
    lea     (%r9, %r12), %r11       /* end of the row                           */
    cmp     %r11, %rax
    jae     .Lnext2
.Ltaill2:
    vmulsd  (%rax), %xmm0, %xmm1    /* A[j][i] * y_2[j]                         */
    vaddsd  (%r10), %xmm1, %xmm1    /* + x2[i]                                  */
    vmovsd  %xmm1, (%r10)
    add     $8, %rax
    add     $8, %r10
    cmp     %r11, %rax
    jb      .Ltaill2
.Lnext2:
    add     %r12, %r9               /* next row of A                            */
    add     $8, %r8                 /* next y_2 element                         */
    dec     %rdi
    jnz     .Louter2

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   mvt, .-mvt
