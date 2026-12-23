/*
 * jacobi2d(long tsteps, long n, double *A, double *B)
 *
 *   A and B are n x n matrices stored row major: element (i,j) is at
 *   base[i*n + j].  Both are read and written.
 *
 *   for (t = 0; t < tsteps; t++) {
 *       for (i = 1; i <= n-2; i++)
 *           for (j = 1; j <= n-2; j++)
 *               B[i*n+j] = 0.2 * ( A[i*n+j]      + A[i*n+j-1]   + A[i*n+j+1]
 *                                 + A[(i-1)*n+j] + A[(i+1)*n+j] );
 *       for (i = 1; i <= n-2; i++)
 *           for (j = 1; j <= n-2; j++)
 *               A[i*n+j] = 0.2 * ( B[i*n+j]      + B[i*n+j-1]   + B[i*n+j+1]
 *                                 + B[(i-1)*n+j] + B[(i+1)*n+j] );
 *   }
 *
 *   Border rows and columns are never written (n >= 3, tsteps >= 1).
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 * Preserved: rbx, rbp, r12, r13, r15 (and all flags/memory of course).
 *
 * Inner loop works on 4 doubles at a time with AVX (vmovupd / vaddpd /
 * vmulpd); a scalar AVX loop handles the remaining 0..3 columns.
 */

        .section        .rodata, "a", @progbits
        .align  8
.LC0:                           /* 0.2 as IEEE double */
        .double 0.2

        .text

/*
 * JPHASE src, dst   --  one propagation: dst[interior] = stencil(src)
 *
 * Inputs:  \src, \dst  = base pointers of source / destination matrix
 *          %rsi        = n            %r15 = n*8 (row stride in bytes)
 *          %ymm5       = 0.2 broadcast to 4 doubles
 * Scratch: rax, rcx, rdx, rbx, rbp (unmodified across rows by caller),
 *          r8, r9, r10, r11.
 *
 * r8  = src  row i-1        (start of that row)
 * r9  = src  row i
 * r10 = src  row i+1
 * r11 = dst  row i
 */
        .macro  JPHASE src, dst

        leaq    -2(%rsi), %rbx          /* rows = n-2                */
        testq   %rbx, %rbx
        jle     .Lph_end\@

        movq    %rbx, %rbp
        shrq    $2, %rbp                /* rbp = vcnt = (n-2) >> 2   */

        movq    \src, %r8               /* r8  = src + 0*stride      */
        leaq    (\src, %r15), %r9       /* r9  = src + 1*stride      */
        leaq    (\src, %r15, 2), %r10   /* r10 = src + 2*stride      */
        leaq    (\dst, %r15), %r11      /* r11 = dst + 1*stride      */

.Lrows\@:
        movq    %rbp, %rcx              /* vector iterations         */
        leaq    -2(%rsi), %rdx
        andq    $3, %rdx                /* scalar remainder count    */
        testq   %rcx, %rcx
        jle     .Ltail\@

        .p2align 4
.Lvec\@:
        vmovupd (%r9), %ymm1            /* A[i][j .. j+3]            */
        vmovupd -8(%r9), %ymm0          /* A[i][j-1 .. j+2]          */
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd 8(%r9), %ymm2           /* A[i][j+1 .. j+4]          */
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd (%r8), %ymm3            /* A[i-1][j .. j+3]          */
        vaddpd  %ymm3, %ymm1, %ymm1
        vmovupd (%r10), %ymm4           /* A[i+1][j .. j+3]          */
        vaddpd  %ymm4, %ymm1, %ymm1
        vmulpd  %ymm5, %ymm1, %ymm1     /* * 0.2                     */
        vmovupd %ymm1, (%r11)           /* write dst row             */

        addq    $32, %r8
        addq    $32, %r9
        addq    $32, %r10
        addq    $32, %r11
        decq    %rcx
        jnz     .Lvec\@

.Ltail\@:
        testq   %rdx, %rdx
        jz      .Lrow_next\@

        .p2align 4
.Lsca\@:
        vmovsd  -8(%r9), %xmm0
        vaddsd  (%r9), %xmm0, %xmm0
        vaddsd  8(%r9), %xmm0, %xmm0
        vaddsd  (%r8), %xmm0, %xmm0
        vaddsd  (%r10), %xmm0, %xmm0
        vmulsd  %xmm5, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)
        addq    $8, %r8
        addq    $8, %r9
        addq    $8, %r10
        addq    $8, %r11
        decq    %rdx
        jnz     .Lsca\@

.Lrow_next\@:
        /* pointers advanced by 8*(n-2) inside the loops; the next row's
           first interior element is 8*n further on  ->  add 16 bytes here */
        addq    $16, %r8
        addq    $16, %r9
        addq    $16, %r10
        addq    $16, %r11
        decq    %rbx
        jnz     .Lrows\@

.Lph_end\@:
        .endm

        .p2align 4
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r15

        movq    %rdx, %r12              /* r12 = A                   */
        movq    %rcx, %r13              /* r13 = B                   */
        movq    %rsi, %r15
        shlq    $3, %r15                /* r15 = n*8 (row stride)    */

        testq   %rdi, %rdi
        jle     .Ldone

        vbroadcastsd .LC0(%rip), %ymm5  /* ymm5 = 0.2 0.2 0.2 0.2    */

.Ltstep:
        JPHASE  %r12, %r13              /* B[interior] := stencil(A) */
        JPHASE  %r13, %r12              /* A[interior] := stencil(B) */
        decq    %rdi
        jnz     .Ltstep

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   jacobi2d, .-jacobi2d

        .section        .note.GNU-stack, "", @progbits
