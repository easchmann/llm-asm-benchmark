/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * 2-D Jacobi stencil over two n x n row-major matrices:
 *
 *   repeat tsteps times:
 *     for 1 <= i,j <= n-2:
 *       B[i*n+j] = 0.2 * (A[i*n+j] + A[(i-1)*n+j] + A[(i+1)*n+j]
 *                                  + A[i*n+j-1] + A[i*n+j+1]);
 *     then for 1 <= i,j <= n-2:
 *       A[i*n+j] = 0.2 * (B[i*n+j] + B[(i-1)*n+j] + B[(i+1)*n+j]
 *                                  + B[i*n+j-1] + B[i*n+j+1]);
 *
 * Border rows/columns of both arrays are never written.
 *
 * GNU assembler (AT&T syntax), x86-64 System V.
 * The inner loop is vectorized with AVX (four doubles per iteration),
 * the remaining column(s) of each row are handled by a scalar tail.
 * All sizes come from the runtime arguments; no function is called.
 */

        .section .rodata
        .align  8
.Lconst_0_2:
        .double 0.2

        .text

/*
 * STENCIL_PASS src, dst -- one full stencil sweep.
 *
 * Relies on caller-set-up registers:
 *   %r15 = n*8 (bytes per row), %r13 = -n*8, %r14 = n-2,
 *   %ymm5 = 0.2 broadcast to all lanes,
 *   \src, \dst = registers holding the two matrix base pointers.
 * Effect:
 *   for 1 <= i,j <= n-2:
 *     dst[i][j] = 0.2 * (src[i][j] + src[i][j-1] + src[i][j+1]
 *                              + src[i-1][j] + src[i+1][j])
 * Clobbers:  %rax, %r8, %r9, %r10, %r11, %rbx, %rbp, %r12, %ymm0-%ymm4
 * Preserves: \src, \dst, %rdi, %r13, %r14, %r15, %ymm5
 */
        .macro STENCIL_PASS src, dst
        mov     \src, %rbx
        add     %r15, %rbx              /* %rbx -> row i=1 of src */
        mov     \dst, %r12
        add     %r15, %r12              /* %r12 -> row i=1 of dst */
        lea     -40(%r15), %r11         /* last vector start offset (col n-5) */
        lea     -16(%r15), %r8          /* last interior column offset (col n-2) */
        mov     %r14, %rbp              /* number of interior rows = n-2 */
.Lrow_\@:
        lea     (%rbx,%r13), %r9        /* row i-1 of src */
        lea     (%rbx,%r15), %r10       /* row i+1 of src */
        mov     $8, %rax                /* byte offset of column j=1 */

        cmp     %r11, %rax
        ja      .Lscalar_setup_\@
        .p2align 4
.Lvec_\@:
        vmovupd (%rbx,%rax), %ymm0      /* center: src[i]  [j   .. j+3] */
        vmovupd -8(%rbx,%rax), %ymm1    /* left:   src[i]  [j-1 .. j+2] */
        vmovupd 8(%rbx,%rax), %ymm2     /* right:  src[i]  [j+1 .. j+4] */
        vmovupd (%r9,%rax), %ymm3       /* above:  src[i-1][j   .. j+3] */
        vmovupd (%r10,%rax), %ymm4      /* below:  src[i+1][j   .. j+3] */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm0, %ymm0
        vaddpd  %ymm4, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vmovupd %ymm0, (%r12,%rax)
        add     $32, %rax
        cmp     %r11, %rax
        jbe     .Lvec_\@

.Lscalar_setup_\@:
        cmp     %r8, %rax
        ja      .Lrow_next_\@
        .p2align 4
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
        jbe     .Lscalar_\@

.Lrow_next_\@:
        add     %r15, %rbx              /* advance to next interior row */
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
        shl     $3, %r15                /* %r15 = n * 8 (bytes per row) */
        lea     -2(%rsi), %r14          /* %r14 = n - 2 (interior count) */
        mov     %r15, %r13
        neg     %r13                    /* %r13 = -(n * 8) */

        vmovsd  .Lconst_0_2(%rip), %xmm5
        vbroadcastsd %xmm5, %ymm5       /* %ymm5 = 0.2 in every lane */

        test    %rdi, %rdi              /* tsteps == 0 -> nothing to do */
        jz      .Ldone
        test    %r14, %r14              /* n < 3 -> no interior points */
        jz      .Ldone

.Ltimestep:
        STENCIL_PASS %rdx, %rcx         /* sweep: A -> B */
        STENCIL_PASS %rcx, %rdx         /* sweep: B -> A */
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
