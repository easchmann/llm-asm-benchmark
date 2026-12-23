/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * 5-point 2-D Jacobi stencil.  One time step consists of two full sweeps:
 *
 *   for 1 <= i,j <= n-2:
 *       B[i*n+j] = 0.2 * (A[i*n+j] + A[i*n+j-1] + A[i*n+j+1]
 *                                  + A[(i-1)*n+j] + A[(i+1)*n+j]);
 *   for 1 <= i,j <= n-2:
 *       A[i*n+j] = 0.2 * (B[i*n+j] + B[i*n+j-1] + B[i*n+j+1]
 *                                  + B[(i-1)*n+j] + B[(i+1)*n+j]);
 *
 * Border rows and columns of both matrices are only read, never written.
 *
 * GNU assembler, AT&T syntax, x86-64 System V.  Inner loop is vectorized
 * with AVX (4 doubles per iteration), remaining columns handled by a
 * scalar tail.  All column offsets are compared with SIGNED conditional
 * jumps: the vector loop upper bound 8*(n-2)-24 is negative when n < 6,
 * and unsigned tests would turn it into a huge limit, making the vector
 * loop run past the end of the matrix and crash.  The scalar tail covers
 * every left-over interior column, so this works for every n >= 3.
 *
 * Callee-saved setup (kept across the whole call):
 *   %r15 = 8*n   row stride in bytes
 *   %r13 = -8*n
 *   %r14 = n-2   interior width == interior height
 *   %ymm5 = 0.2 broadcast to all lanes
 */

        .section        .rodata
        .align          8
.Lc_0_2:
        .double         0.2

        .text

/*
 * STENCIL_PASS src, dst -- one complete stencil sweep, reading from src
 * and writing into dst, using:
 *   %r15 (stride), %r13 (-stride), %r14 (n-2), %ymm5 (0.2),
 * all of which must be set up by the caller and are left unchanged.
 * Clobbers: %rax, %rbx, %rbp, %r8-%r12, %ymm0-%ymm4.
 * Preserves: %rdi (tsteps counter), %rdx, %rcx (matrix pointers).
 */
        .macro  STENCIL_PASS src, dst
        mov     \src, %rbx
        add     %r15, %rbx              /* %rbx -> src row i = 1 */
        mov     \dst, %r12
        add     %r15, %r12              /* %r12 -> dst row i = 1 */
        lea     (,%r14,8), %r8          /* %r8  = 8*(n-2): byte offset of last interior column */
        lea     -24(,%r14,8), %r11      /* %r11 = 8*(n-2)-24: last legal 4-col vector start */
        mov     %r14, %rbp              /* %rbp = number of interior rows */

.Lrow_\@:
        lea     (%rbx,%r13), %r9        /* src row i-1 */
        lea     (%rbx,%r15), %r10       /* src row i+1 */
        mov     $8, %rax                /* %rax = byte offset of column j = 1 */

        cmp     %r11, %rax
        jg      .Ltail_\@               /* no 4-wide group fits -> all scalar (signed test) */
.Lvec_\@:
        vmovupd (%rbx,%rax), %ymm0      /* center: cols j .. j+3   */
        vmovupd -8(%rbx,%rax), %ymm1    /* left:   cols j-1 .. j+2 */
        vmovupd 8(%rbx,%rax), %ymm2     /* right:  cols j+1 .. j+4 */
        vmovupd (%r9,%rax), %ymm3       /* above:  row i-1, cols j .. j+3 */
        vmovupd (%r10,%rax), %ymm4      /* below:  row i+1, cols j .. j+3 */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, (%r12,%rax)      /* stores cols j .. j+3, all interior */
        add     $32, %rax
        cmp     %r11, %rax
        jle     .Lvec_\@                /* signed test */

.Ltail_\@:
        cmp     %r8, %rax
        jg      .Lrow_end_\@            /* no trailing columns (signed test) */
.Lscalar_\@:
        vmovsd  (%rbx,%rax), %xmm0
        vaddsd  -8(%rbx,%rax), %xmm0, %xmm0     /* left  */
        vaddsd  8(%rbx,%rax), %xmm0, %xmm0      /* right */
        vaddsd  (%r9,%rax), %xmm0, %xmm0        /* above */
        vaddsd  (%r10,%rax), %xmm0, %xmm0       /* below */
        vmulsd  %xmm5, %xmm0, %xmm0
        vmovsd  %xmm0, (%r12,%rax)
        add     $8, %rax
        cmp     %r8, %rax
        jle     .Lscalar_\@             /* signed test */

.Lrow_end_\@:
        add     %r15, %rbx
        add     %r15, %r12
        dec     %rbp
        jnz     .Lrow_\@
        .endm

        .globl  jacobi2d
        .type   jacobi2d, @function
        .p2align 4
jacobi2d:
        /* %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B */
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rsi, %r15
        shl     $3, %r15                /* %r15 = 8*n (bytes per row) */
        lea     -2(%rsi), %r14          /* %r14 = n-2 (interior width/height) */
        mov     %r15, %r13
        neg     %r13                    /* %r13 = -8*n */

        vbroadcastsd .Lc_0_2(%rip), %ymm5

        test    %rdi, %rdi              /* tsteps == 0 -> nothing to do */
        jz      .Ldone
        test    %r14, %r14              /* n < 3 -> no interior points */
        jz      .Ldone

.Ltimestep:
        STENCIL_PASS %rdx, %rcx         /* full sweep: A -> B */
        STENCIL_PASS %rcx, %rdx         /* full sweep: B -> A */
        dec     %rdi
        jnz     .Ltimestep

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   jacobi2d, .-jacobi2d
