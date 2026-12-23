/*
 * void jacobi2d(long tsteps, long n, double *A, double *B);
 *
 * x86-64 System V ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Row-major storage: element (i,j) of matrix M lives at M[i*n + j].
 *
 * Every time step performs two full interior sweeps:
 *   B <- A   then   A <- B
 * These are independent of each other (all of the source is unchanged
 * during a sweep), so the whole computation is just 2*tsteps alternating
 * sweeps B<-A, A<-B, B<-A, ...
 *
 * The accumulation order per element is exactly the one written in C:
 *   t = a[i][j]; t += a[i][j-1]; t += a[i][j+1]; t += a[i+1][j];
 *   t += a[i-1][j];  d[i][j] = 0.2 * t;
 * so results are bit-identical to a strict-IEEE & reference build.
 */

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* nothing to do for tsteps <= 0 or n < 3 */
        testq   %rdi, %rdi
        jle     .Ldone
        cmpq    $3, %rsi
        jl      .Ldone

        movq    %rdx, %r9               /* source matrix of the current sweep */
        movq    %rcx, %r10              /* destination matrix                */
        movq    %rsi, %rbx
        shlq    $3, %rbx                /* row stride = 8*n bytes            */

        leaq    -2(%rsi), %r12          /* interior rows: n-2                */
        movq    %r12, %r13
        andq    $-4, %r13               /* (n-2) & ~3 columns                */
        shlq    $3, %r13                /* ... as bytes for the AVX loop     */
        movq    %r12, %r14
        andq    $3, %r14                /* columns left for the scalar tail  */

        leaq    (%rdi,%rdi), %r8        /* total sweep count = 2*tsteps      */

        vbroadcastsd .Lc02(%rip), %ymm15 /* 0.2 in every lane                */

.Lpass:
        /* pointers to column j = 1 of the four rows involved */
        leaq    8(%r9), %r15            /* src[i-1][j]  */
        leaq    8(%r9,%rbx), %r11       /* src[i  ][j]  */
        leaq    8(%r9,%rbx,2), %rax     /* src[i+1][j]  */
        leaq    8(%r10,%rbx), %rdi      /* dst[i  ][j]  */
        movq    %r12, %rsi              /* rows remaining */

.Lrow:
        testq   %r13, %r13
        jz      .Ltail
        xorq    %rcx, %rcx
.Lvec:
        vmovupd (%r11,%rcx), %ymm0      /* a[i  ][j .. j+3]   */
        vmovupd -8(%r11,%rcx), %ymm1    /* a[i  ][j-1 .. ]    */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%r11,%rcx), %ymm1     /* a[i  ][j+1 .. ]    */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rax,%rcx), %ymm1      /* a[i+1][j .. ]      */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%r15,%rcx), %ymm1      /* a[i-1][j .. ]      */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0    /* * 0.2              */
        vmovupd %ymm0, (%rdi,%rcx)
        addq    $32, %rcx
        cmpq    %r13, %rcx
        jb      .Lvec

.Ltail:
        testq   %r14, %r14
        jz      .Lrowend
        movq    %r13, %rcx              /* first scalar column offset */
        movq    %r14, %rdx              /* scalar columns left        */
.Ltailloop:
        vmovsd  (%r11,%rcx), %xmm0
        vaddsd  -8(%r11,%rcx), %xmm0, %xmm0
        vaddsd  8(%r11,%rcx), %xmm0, %xmm0
        vaddsd  (%rax,%rcx), %xmm0, %xmm0
        vaddsd  (%r15,%rcx), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi,%rcx)
        addq    $8, %rcx
        decq    %rdx
        jnz     .Ltailloop

.Lrowend:
        movq    %r11, %r15              /* row i-1 <- row i   */
        movq    %rax, %r11              /* row i   <- row i+1 */
        addq    %rbx, %rax              /* row i+1 += stride  */
        addq    %rbx, %rdi              /* dst row += stride  */
        decq    %rsi
        jnz     .Lrow

        xchgq   %r9, %r10               /* next sweep: source <-> destination */
        decq    %r8
        jnz     .Lpass

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   jacobi2d, .-jacobi2d

        .section        .rodata
        .align  8
.Lc02:
        .quad   0x3FC999999999999A      /* double 0.2 */
        .section        .note.GNU-stack,"",@progbits
