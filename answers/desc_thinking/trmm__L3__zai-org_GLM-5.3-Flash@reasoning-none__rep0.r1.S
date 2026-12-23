/* call-id: 213936 */
/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * Computes  B <- alpha * A^T * B, where A is an m x m unit lower
 * triangular matrix (its diagonal counts as 1 and only the strictly
 * lower entries A[k][i], k > i, are ever read) and B is an m x n
 * matrix, both row-major.  B is overwritten in place.
 *
 * Row i of A^T*B is
 *     out[i][j] = B[i][j] + sum_{k=i+1 .. m-1} A[k][i] * B[k][j]
 * so output row i can be computed in place: rows k > i still hold
 * their original values at that time (rows are finalized top to
 * bottom), and rows < i are already final and never read again.
 *
 * Vectorization: each output row is processed in blocks of 4 AVX
 * vectors (16 doubles), then remaining full 4-double vectors, then a
 * scalar tail - all sizes are runtime values.  A[k][i] is walked with
 * the row stride m*8, the B[k] rows with stride n*8.
 *
 * IMPORTANT FIX: the per-k accumulation loops trip-test BEFORE the
 * first memory access (proper "while" loops).  The previous version
 * was do-while and always performed one iteration, so on the last
 * output row (i = m-1, which needs zero k-iterations) it read past
 * the end of A and B and added garbage to the result.
 *
 * GNU assembler, AT&T syntax, x86-64 System V (Linux).  Leaf function,
 * uses only SSE2/AVX instructions (no AVX-512, no FMA, no calls).
 *
 * Register map:
 *   %rbx = n*8 (B row stride)      %rbp = m*8 (A row stride)
 *   %r12 = bytes of 16-double block region of a row
 *   %r13 = bytes of full 4-double vector region of a row
 *   %r14 = B    %r15 = A
 *   %r10 = Bend = B + m*n*8        %r9  = B row i base
 *   %r11 = &A[(i+1)*m + i]         %ymm6/%xmm8 = alpha
 */

        .text
        .p2align 4
        .globl  trmm
        .type   trmm, @function

/* %rdi = m   %rsi = n   %xmm0 = alpha   %rdx = A   %rcx = B */
trmm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdx, %r15           /* %r15 = A */
        movq    %rcx, %r14           /* %r14 = B */
        vmovapd %xmm0, %xmm8         /* %xmm8 = alpha (scalar) */
        vbroadcastsd %xmm0, %ymm6    /* %ymm6 = alpha broadcast to 4 lanes */

        movq    %rsi, %rbx
        shlq    $3, %rbx             /* %rbx = n*8  : B row stride, bytes */
        movq    %rdi, %rbp
        shlq    $3, %rbp             /* %rbp = m*8  : A row stride, bytes */

        movq    %rdi, %r10
        imulq   %rbx, %r10           /* m * n * 8 */
        addq    %r14, %r10           /* %r10 = B + m*n*8 (one past last row) */

        movq    %rsi, %r12
        shrq    $4, %r12
        shlq    $7, %r12             /* %r12 = bytes of leading 16-double blocks */
        movq    %rsi, %r13
        shrq    $2, %r13
        shlq    $5, %r13             /* %r13 = bytes of leading 4-double vectors */

        leaq    (%r15,%rbp), %r11    /* %r11 = &A[(i+1)*m + i] for i = 0 */
        movq    %r14, %r9            /* %r9 = B base of output row i (i = 0) */

        cmpq    %r10, %r9            /* nothing to do if m == 0 */
        jae     .Ldone

.Lrow:                               /* ---- compute output row at %r9 ---- */

        /* 1) leading blocks of 4 x 256-bit (16 doubles) */
        leaq    (%r9,%r12), %rdx     /* %rdx = one past block region */
        movq    %r9, %rsi
.Lblk:
        cmpq    %rdx, %rsi
        jae     .Lblk_end
        vmovupd (%rsi), %ymm0        /* accumulator = B[i][block] */
        vmovupd 32(%rsi), %ymm1
        vmovupd 64(%rsi), %ymm2
        vmovupd 96(%rsi), %ymm3
        movq    %r11, %rax           /* %rax = &A[k][i], k = i+1 */
        leaq    (%rsi,%rbx), %r8     /* %r8 = B[k][block], k = i+1 */
.Lk_blk:
        cmpq    %r10, %r8            /* while (k < m) */
        jae     .Lk_blk_end
        vbroadcastsd (%rax), %ymm4   /* a = A[k][i] */
        vmulpd  (%r8), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0  /* acc += a * B[k][...] */
        vmulpd  32(%r8), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmulpd  64(%r8), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vmulpd  96(%r8), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    %rbp, %rax           /* next A row: stride m*8 */
        addq    %rbx, %r8            /* next B row: stride n*8 */
        jmp     .Lk_blk
.Lk_blk_end:
        vmulpd  %ymm6, %ymm0, %ymm0  /* B[i][block] = alpha * acc */
        vmulpd  %ymm6, %ymm1, %ymm1
        vmulpd  %ymm6, %ymm2, %ymm2
        vmulpd  %ymm6, %ymm3, %ymm3
        vmovupd %ymm0, (%rsi)
        vmovupd %ymm1, 32(%rsi)
        vmovupd %ymm2, 64(%rsi)
        vmovupd %ymm3, 96(%rsi)
        addq    $128, %rsi
        jmp     .Lblk
.Lblk_end:

        /* 2) remaining full 4-double vectors */
        leaq    (%r9,%r13), %rcx     /* %rcx = one past vector region */
.Lvec:
        cmpq    %rcx, %rsi
        jae     .Lvec_end
        vmovupd (%rsi), %ymm0
        movq    %r11, %rax
        leaq    (%rsi,%rbx), %r8
.Lk_vec:
        cmpq    %r10, %r8            /* while (k < m) */
        jae     .Lk_vec_end
        vbroadcastsd (%rax), %ymm4
        vmulpd  (%r8), %ymm4, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq    %rbp, %rax
        addq    %rbx, %r8
        jmp     .Lk_vec
.Lk_vec_end:
        vmulpd  %ymm6, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi)
        addq    $32, %rsi
        jmp     .Lvec
.Lvec_end:

        /* 3) scalar tail (up to 3 columns) */
        leaq    (%r9,%rbx), %rdx     /* %rdx = one past end of row */
.Ltail:
        cmpq    %rdx, %rsi
        jae     .Ltail_end
        vmovsd  (%rsi), %xmm0        /* acc = B[i][j] */
        movq    %r11, %rax
        leaq    (%rsi,%rbx), %r8
.Lk_tail:
        cmpq    %r10, %r8            /* while (k < m) */
        jae     .Lk_tail_end
        vmovsd  (%rax), %xmm1        /* a = A[k][i] */
        vmulsd  (%r8), %xmm1, %xmm1  /* a * B[k][j] */
        vaddsd  %xmm1, %xmm0, %xmm0  /* acc += ... */
        addq    %rbp, %rax
        addq    %rbx, %r8
        jmp     .Lk_tail
.Lk_tail_end:
        vmulsd  %xmm8, %xmm0, %xmm0  /* B[i][j] = alpha * acc */
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi
        jmp     .Ltail
.Ltail_end:

        /* advance to the next output row / next coefficient column */
        addq    %rbx, %r9            /* row i -> i+1 : stride n*8 */
        addq    %rbp, %r11           /* next column of A: stride m*8 ... */
        addq    $8, %r11             /* ... plus the column offset +1 */
        cmpq    %r10, %r9
        jb      .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
