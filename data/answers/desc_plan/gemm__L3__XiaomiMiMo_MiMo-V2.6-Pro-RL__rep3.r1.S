/*
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B);
 *
 *   C[i][j] = alpha * ( sum_k A[i][k] * B[k][j] ) + beta * C[i][j]
 *
 * Row-major doubles; A is ni x nk, B is nk x nj, C is ni x nj.
 * GNU assembler, AT&T syntax, x86-64 SysV ABI.
 *
 * NOTE on register use: alpha/beta live in %ymm5/%ymm6 (lane 0 also
 * serves the scalar tail via %xmm5/%xmm6).  They are NOT kept in
 * %xmm0/%xmm1, because the vector kernels write %ymm0/%ymm1, which
 * would clobber the low 128 bits and hence alpha/beta.
 */

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        /* -------- callee-saved registers we use -------- */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* -------- persistent register setup --------
         *   %rbx = B base                    %r12 = nj*8   (B,C row stride)
         *   %r14 = A base                    %r13 = nk*8   (A row stride)
         *   %r15 = C base                    %rdi = row counter (ni)
         *   %rsi = nj (kept)                 %rbp = beta != 0 flag
         *   %ymm5 = alpha broadcast          %ymm6 = beta broadcast
         */
        movq    %r9, %rbx
        movq    %r8, %r14
        movq    %rcx, %r15

        movq    %rdx, %r13
        shlq    $3, %r13                /* nk*8  */
        movq    %rsi, %r12
        shlq    $3, %r12                /* nj*8  */

        /* beta == 0 (either sign) => do not read C during the update */
        vmovq   %xmm1, %rax
        shlq    $1, %rax                /* drop the sign bit */
        setne   %al
        movzbl  %al, %ebp               /* %rbp = 1  <=>  beta != 0 */

        /* broadcast alpha and beta to all 4 lanes */
        vbroadcastsd %xmm0, %ymm5       /* alpha */
        vbroadcastsd %xmm1, %ymm6       /* beta  (only used when %rbp != 0) */

        /* ==================== row loop ==================== */
.Lrow:
        leaq    (%r14,%r13), %r11       /* Aend = Arow + nk*8 */
        movq    %rsi, %rdx
        shrq    $3, %rdx                /* q8    = nj / 8   */
        movq    %rsi, %r10
        andq    $7, %r10                /* left  = nj & 7   */
        xorl    %ecx, %ecx              /* joff  = 0        */

        testq   %rdx, %rdx
        je      .Lafter8

        /* --------- 8 columns per step (2 YMM accumulators) --------- */
.Lv8:
        movq    %r14, %rax              /* ap = Arow            */
        leaq    (%rbx,%rcx), %r8        /* bp = B + joff        */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1

.Lk8:
        vbroadcastsd (%rax), %ymm2      /* A[i][k]              */
        vmovupd (%r8), %ymm3            /* B[k][j0..j0+3]       */
        vmovupd 32(%r8), %ymm4          /* B[k][j0+4..j0+7]     */
        vmulpd  %ymm3, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmulpd  %ymm4, %ymm2, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1
        addq    $8, %rax
        addq    %r12, %r8
        cmpq    %r11, %rax
        jne     .Lk8

        /* --------- C update: C = alpha*acc + beta*C --------- */
        leaq    (%r15,%rcx), %r9        /* cp = C + joff        */
        vmulpd  %ymm5, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm1, %ymm1
        testq   %rbp, %rbp
        je      .Ls8
        vmovupd (%r9), %ymm7
        vmulpd  %ymm6, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm0, %ymm0
        vmovupd 32(%r9), %ymm7
        vmulpd  %ymm6, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm1, %ymm1
.Ls8:
        vmovupd %ymm0, (%r9)
        vmovupd %ymm1, 32(%r9)

        addq    $64, %rcx
        decq    %rdx
        jne     .Lv8

        /* ----------- optional 4-column block ----------- */
.Lafter8:
        cmpq    $4, %r10
        jb      .Lscalar

        movq    %r14, %rax
        leaq    (%rbx,%rcx), %r8
        vxorpd  %ymm0, %ymm0, %ymm0

.Lk4:
        vbroadcastsd (%rax), %ymm2
        vmovupd (%r8), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        addq    $8, %rax
        addq    %r12, %r8
        cmpq    %r11, %rax
        jne     .Lk4

        leaq    (%r15,%rcx), %r9
        vmulpd  %ymm5, %ymm0, %ymm0
        testq   %rbp, %rbp
        je      .Ls4
        vmovupd (%r9), %ymm7
        vmulpd  %ymm6, %ymm7, %ymm7
        vaddpd  %ymm7, %ymm0, %ymm0
.Ls4:
        vmovupd %ymm0, (%r9)
        addq    $32, %rcx
        subq    $4, %r10

        /* ----------- scalar tail: 0..3 columns -----------
         * alpha and beta are taken from lane 0 of %ymm5/%ymm6
         * (i.e. %xmm5/%xmm6): %xmm0/%xmm1 were destroyed by the
         * vector kernel's writes to %ymm0/%ymm1.                    */
.Lscalar:
        testq   %r10, %r10
        je      .Lrow_next

.Lcol:
        movq    %r14, %rax
        leaq    (%rbx,%rcx), %r8
        vxorpd  %xmm2, %xmm2, %xmm2     /* accumulator */

.Lck:
        vmovsd  (%rax), %xmm3
        vmulsd  (%r8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $8, %rax
        addq    %r12, %r8
        cmpq    %r11, %rax
        jne     .Lck

        vmulsd  %xmm5, %xmm2, %xmm2     /* alpha * sum              */
        testq   %rbp, %rbp
        je      .Lcs
        vmovsd  (%r15,%rcx), %xmm3
        vmulsd  %xmm6, %xmm3, %xmm3     /* beta * C[i][j]           */
        vaddsd  %xmm3, %xmm2, %xmm2
.Lcs:
        vmovsd  %xmm2, (%r15,%rcx)

        addq    $8, %rcx
        decq    %r10
        jne     .Lcol

        /* ------------ next row ------------ */
.Lrow_next:
        addq    %r13, %r14              /* Arow += nk*8 */
        addq    %r12, %r15              /* Crow += nj*8 */
        decq    %rdi
        jne     .Lrow

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
