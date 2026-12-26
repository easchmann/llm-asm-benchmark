/* --------------------------------------------------------------------------
   void atax(long m, long n, const double *A, const double *x,
             double *y, double *tmp)

   Computes  y = A^T * (A * x)   with A an m x n row-major matrix.

   Algorithm (single streaming pass over A):
       for (i = 0; i < m; i++) {
           t      = sum_j A[i][j] * x[j];      // stored into tmp[i]
           for (j = 0; j < n; j++)
               y[j] += A[i][j] * t;            // y is zeroed on entry
       }
   which is arithmetically identical to  tmp = A*x;  y = A^T*tmp,
   with the summations over i and j performed in increasing order.

   Vectorization: AVX 256-bit packed doubles (4 per register), 16 elements
   per unrolled inner iteration, with cleanup loops for the 4-wide and
   scalar remainders.  No AVX-512 is used.
   -------------------------------------------------------------------------- */

        .text
        .globl  atax
        .type   atax, @function
atax:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* System V AMD64 entry: rdi=m rsi=n rdx=A rcx=x r8=y r9=tmp */

        movq    %rdi, %r12              /* r12 = m                     */
        movq    %rsi, %r13              /* r13 = n                     */
        movq    %rdx, %r14              /* r14 = A (running row ptr)   */
        movq    %rcx, %r15              /* r15 = x (base)              */
        movq    %r9,  %rbx              /* rbx = tmp (running ptr)     */
        /* r8 = y (base, kept for the whole function)                  */

        movq    %r13, %rdi
        shlq    $3, %rdi                /* rdi = row stride = 8*n      */

        movq    %r13, %r10
        shrq    $4, %r10                /* r10 = n / 16   (16-elem blk) */
        movq    %r13, %r11
        shrq    $2, %r11
        andq    $3, %r11                /* r11 = (n/4) % 4  (0..3)     */

        /* ============================ y = 0 ============================ */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r8, %rax
        movq    %r10, %rdx
        testq   %rdx, %rdx
        jz      .Lz4
        .p2align 4
.Lz16:
        vmovupd %ymm0,   (%rax)
        vmovupd %ymm0,  32(%rax)
        vmovupd %ymm0,  64(%rax)
        vmovupd %ymm0,  96(%rax)
        addq    $128, %rax
        decq    %rdx
        jnz     .Lz16
.Lz4:
        movq    %r11, %rdx
        testq   %rdx, %rdx
        jz      .LzS
.Lz4L:
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        decq    %rdx
        jnz     .Lz4L
.LzS:
        movq    %r13, %rdx
        andq    $3, %rdx
        jz      .LzDone
.LzSL:
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax
        decq    %rdx
        jnz     .LzSL
.LzDone:

        /* ====================== main loop over rows ====================== */
        .p2align 4
.Lrow:
        /* ---------- t = dot(A[i,:], x) ---------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        movq    %r14, %rax              /* A pointer                   */
        movq    %r15, %rcx              /* x pointer                   */
        movq    %r10, %rdx
        testq   %rdx, %rdx
        jz      .Ldot4
        .p2align 4
.Ldot16:
        vmovupd   (%rax), %ymm4
        vmovupd   (%rcx), %ymm5
        vmulpd    %ymm5, %ymm4, %ymm4
        vaddpd    %ymm4, %ymm0, %ymm0

        vmovupd  32(%rax), %ymm4
        vmovupd  32(%rcx), %ymm5
        vmulpd    %ymm5, %ymm4, %ymm4
        vaddpd    %ymm4, %ymm1, %ymm1

        vmovupd  64(%rax), %ymm4
        vmovupd  64(%rcx), %ymm5
        vmulpd    %ymm5, %ymm4, %ymm4
        vaddpd    %ymm4, %ymm2, %ymm2

        vmovupd  96(%rax), %ymm4
        vmovupd  96(%rcx), %ymm5
        vmulpd    %ymm5, %ymm4, %ymm4
        vaddpd    %ymm4, %ymm3, %ymm3

        addq    $128, %rax
        addq    $128, %rcx
        decq    %rdx
        jnz     .Ldot16

.Ldot4:
        movq    %r11, %rdx
        testq   %rdx, %rdx
        jz      .LdotRed
.Ldot4L:
        vmovupd   (%rax), %ymm4
        vmovupd   (%rcx), %ymm5
        vmulpd    %ymm5, %ymm4, %ymm4
        vaddpd    %ymm4, %ymm0, %ymm0
        addq    $32, %rax
        addq    $32, %rcx
        decq    %rdx
        jnz     .Ldot4L

.LdotRed:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     /* xmm0[0] = vector sum        */

        movq    %r13, %rdx
        andq    $3, %rdx
        jz      .LdotSDone
.LdotS:
        vmovsd    (%rax), %xmm4
        vmovsd    (%rcx), %xmm5
        vmulsd    %xmm5, %xmm4, %xmm4
        vaddsd    %xmm4, %xmm0, %xmm0
        addq    $8, %rax
        addq    $8, %rcx
        decq    %rdx
        jnz     .LdotS
.LdotSDone:
        vmovsd  %xmm0, (%rbx)           /* tmp[i] = t                  */
        vbroadcastsd %xmm0, %ymm8       /* t broadcast to 4 lanes      */

        /* ---------- y += A[i,:] * t ---------- */
        movq    %r14, %rax              /* re-read the row from start  */
        movq    %r8,  %rcx              /* y pointer                   */
        movq    %r10, %rdx
        testq   %rdx, %rdx
        jz      .Lacc4
        .p2align 4
.Lacc16:
        vmovupd   (%rax), %ymm1
        vmovupd  32(%rax), %ymm2
        vmovupd  64(%rax), %ymm3
        vmovupd  96(%rax), %ymm4

        vmulpd  %ymm8, %ymm1, %ymm1
        vmulpd  %ymm8, %ymm2, %ymm2
        vmulpd  %ymm8, %ymm3, %ymm3
        vmulpd  %ymm8, %ymm4, %ymm4

        vaddpd    (%rcx), %ymm1, %ymm1
        vaddpd   32(%rcx), %ymm2, %ymm2
        vaddpd   64(%rcx), %ymm3, %ymm3
        vaddpd   96(%rcx), %ymm4, %ymm4

        vmovupd %ymm1,   (%rcx)
        vmovupd %ymm2,  32(%rcx)
        vmovupd %ymm3,  64(%rcx)
        vmovupd %ymm4,  96(%rcx)

        addq    $128, %rax
        addq    $128, %rcx
        decq    %rdx
        jnz     .Lacc16

.Lacc4:
        movq    %r11, %rdx
        testq   %rdx, %rdx
        jz      .LaccS
.Lacc4L:
        vmovupd   (%rax), %ymm1
        vmulpd  %ymm8, %ymm1, %ymm1
        vaddpd    (%rcx), %ymm1, %ymm1
        vmovupd %ymm1, (%rcx)
        addq    $32, %rax
        addq    $32, %rcx
        decq    %rdx
        jnz     .Lacc4L

.LaccS:
        movq    %r13, %rdx
        andq    $3, %rdx
        jz      .LaccSDone
.LaccSL:
        vmovsd    (%rax), %xmm1
        vmulsd    %xmm8, %xmm1, %xmm1
        vaddsd    (%rcx), %xmm1, %xmm1
        vmovsd  %xmm1, (%rcx)
        addq    $8, %rax
        addq    $8, %rcx
        decq    %rdx
        jnz     .LaccSL
.LaccSDone:

        /* next row / next tmp entry */
        addq    %rdi, %r14
        addq    $8,   %rbx
        decq    %r12
        jnz     .Lrow

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
