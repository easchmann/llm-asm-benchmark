/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * A and B are n x n matrices stored row-major; element (i,j) lives at
 * A[i*n + j] / B[i*n + j].  For every interior element  1 <= i,j <= n-2
 * one half-sweep  src -> dst  performs
 *
 *     dst[i][j] = 0.2 * ( src[i][j] + src[i][j-1] + src[i][j+1]
 *                                 + src[i-1][j] + src[i+1][j] )
 *
 * One call repeats "A -> B, then B -> A" tsteps times, i.e. 2*tsteps
 * half-sweeps, alternating the roles of src and dst.  Border rows 0, n-1
 * and columns 0, n-1 are only ever read, never written.  A and B do not
 * overlap, so source reads and destination writes can proceed unbuffered.
 *
 * Registers
 *   rbx  = src, rbp = dst
 *   r13  = row stride in bytes = 8*n
 *   r15  = m = n-2 (interior rows and interior columns)
 *   r14  = remaining half-sweeps = 2*tsteps
 *   r8 / r10 / r9 / r11 = scan pointers at column j of up / centre /
 *         down source rows and of the destination row
 *   rdi, rsi, rcx = loop counters (one per loop, recomputed each row)
 *   ymm7 = 4 x 0.2, xmm7 its low double
 *
 * Note on the row step: during a row the four scan pointers advance by
 * 8*m bytes (every interior column is processed exactly once), so moving
 * them to column 1 of the next row costs  8*n - 8*(n-2) = 16  bytes.
 * (The plan's "add the row stride r13" was wrong for this pointer
 * layout; it is replaced by the +16 step used below.)
 */

        .text
        .p2align    4
        .globl      jacobi2d
        .type       jacobi2d, @function
jacobi2d:
        pushq       %rbx
        pushq       %rbp
        pushq       %r13
        pushq       %r14
        pushq       %r15
        /* rsp is 16-byte aligned; no stack slots are used */

        testq       %rdi, %rdi          /* tsteps <= 0 -> nothing to do  */
        jle         .Lret
        cmpq        $3, %rsi            /* n < 3 -> empty interior       */
        jl          .Lret

        movq        %rdx, %rbx          /* src = A                       */
        movq        %rcx, %rbp          /* dst = B                       */
        movq        %rsi, %r13
        shlq        $3, %r13            /* r13 = 8*n = row stride        */
        leaq        -2(%rsi), %r15      /* r15 = m = n-2                 */
        leaq        (%rdi,%rdi), %r14   /* r14 = 2*tsteps half-sweeps    */

        vmovupd     .Lcst(%rip), %ymm7  /* 4 x 0.2 */

/* ----------------------------------------------------------------
 * Half-sweep kernel.  Pointer invariant at the top of a row i:
 *   r8  -> (i-1, 1), r10 -> (i, 1), r9 -> (i+1, 1), r11 -> dst (i, 1)
 * ---------------------------------------------------------------- */
.Lsweep:
        movq        %r15, %rsi          /* m rows to process             */

        leaq        8(%rbx), %r8            /* up    : row i-1, col 1  */
        leaq        8(%rbx,%r13), %r10      /* centre: row i  , col 1  */
        leaq        8(%rbx,%r13,2), %r9     /* down  : row i+1, col 1  */
        leaq        8(%rbp,%r13), %r11      /* dest  : row i  , col 1  */

.Lrow:
        movq        %r15, %rdi
        shrq        $2, %rdi            /* nv = floor(m/4) vector blocks */
        testq       %rdi, %rdi
        jz          .Ltail_head

        .p2align    4
.Lvec:
        /* 4 columns j..j+3; loads cover j-1 .. j+4 of this row and
         * j .. j+3 of the rows above and below, all inside the matrix. */
        vmovupd     (%r10), %ymm0            /* centre j..j+3          */
        vaddpd      -8(%r10), %ymm0, %ymm0   /* left   j-1..j+2        */
        vaddpd      8(%r10), %ymm0, %ymm0    /* right  j+1..j+4        */
        vaddpd      (%r8), %ymm0, %ymm0      /* up     j..j+3          */
        vaddpd      (%r9), %ymm0, %ymm0      /* down   j..j+3          */
        vmulpd      %ymm7, %ymm0, %ymm0
        vmovupd     %ymm0, (%r11)
        addq        $32, %r8
        addq        $32, %r10
        addq        $32, %r9
        addq        $32, %r11
        decq        %rdi
        jnz         .Lvec

.Ltail_head:
        movq        %r15, %rcx
        andq        $3, %rcx            /* m mod 4 trailing columns      */
        jz          .Lrow_next

        .p2align    4
.Ltail:
        vmovsd      (%r10), %xmm0
        vaddsd      -8(%r10), %xmm0, %xmm0
        vaddsd      8(%r10), %xmm0, %xmm0
        vaddsd      (%r8), %xmm0, %xmm0
        vaddsd      (%r9), %xmm0, %xmm0
        vmulsd      %xmm7, %xmm0, %xmm0
        vmovsd      %xmm0, (%r11)
        addq        $8, %r8
        addq        $8, %r10
        addq        $8, %r9
        addq        $8, %r11
        decq        %rcx
        jnz         .Ltail

.Lrow_next:
        addq        $16, %r8            /* -> column 1 of the next row   */
        addq        $16, %r10
        addq        $16, %r9
        addq        $16, %r11
        decq        %rsi
        jnz         .Lrow

        xchgq       %rbx, %rbp          /* swap src and dst              */
        decq        %r14
        jnz         .Lsweep

.Lret:
        vzeroupper
        popq        %r15
        popq        %r14
        popq        %r13
        popq        %rbp
        popq        %rbx
        ret

        .size       jacobi2d, .-jacobi2d

        .section    .rodata
        .p2align    5
.Lcst:
        .double     0.2, 0.2, 0.2, 0.2
