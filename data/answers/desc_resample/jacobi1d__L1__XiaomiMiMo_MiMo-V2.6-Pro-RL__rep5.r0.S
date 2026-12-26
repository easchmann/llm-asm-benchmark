/*
 * jacobi1d.S
 *
 *   void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 *   repeat tsteps times:
 *       for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *       for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Implementation notes
 *   - The two mass updates are done with AVX (4 doubles per step,
 *     unaligned loads/stores).  The remaining elements of each update
 *     (at most 3) are finished with scalar operations.
 *   - For a vector step at index i the loads are A[i-1..i+2],
 *     A[i..i+3], A[i+1..i+4]; hence the vector part may only cover
 *     output indices 1 .. n-2 while all loads stay within 0 .. n-1.
 *     The vector bound (endvec) is chosen so that this always holds,
 *     so no access ever goes outside A[0..n-1] / B[0..n-1].
 *   - The order of operations reproduces the C expression exactly:
 *     ((A[i-1] + A[i]) + A[i+1]) / 3.0, using vaddpd/vdivpd, so the
 *     results are bitwise identical to the scalar double computation.
 *   - Element 0 and n-1 of both arrays are never written.
 *   - Only caller-saved registers are used, no stack frame is needed.
 */

        .text
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function

jacobi1d:
        vbroadcastsd    .Lthree(%rip), %ymm3        /* ymm3 = 3.0 3.0 3.0 3.0 */

        cmp     $3, %rsi
        jb      .Ldone                              /* n < 3: nothing to do */

        /*
         * r8  = endvec = 8 * (1 + ((n-2) & ~3))
         *       byte offset just past the last index covered by the vector code
         * r11 = endall = 8 * (n-1)
         *       exclusive byte bound of the whole updated region [1 .. n-2]
         */
        mov     %rsi, %rax
        sub     $2, %rax                            /* n-2 = #updated elements */
        and     $-4, %rax                           /* (n-2) & ~3              */
        lea     8(,%rax,8), %r8                     /* 8 * (1 + ((n-2) & ~3))  */
        lea     -8(,%rsi,8), %r11                   /* 8 * (n-1)               */

        test    %rdi, %rdi
        jle     .Ldone

        .p2align 4
.Louter:
        mov     $8, %r9                             /* r9 = byte offset of index 1 */

        /* -------- first sweep:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3 -------- */
.Lvec1:
        cmp     %r8, %r9
        jae     .Lsca1
        vmovupd -8(%rdx,%r9), %ymm0                 /* A[i-1 .. i+2] */
        vmovupd (%rdx,%r9),  %ymm1                  /* A[i   .. i+3] */
        vmovupd 8(%rdx,%r9), %ymm2                  /* A[i+1 .. i+4] */
        vaddpd  %ymm1, %ymm0, %ymm0                 /* A[i-1] + A[i] */
        vaddpd  %ymm2, %ymm0, %ymm0                 /*        + A[i+1] */
        vdivpd  %ymm3, %ymm0, %ymm0                 /*        / 3      */
        vmovupd %ymm0, (%rcx,%r9)                   /* B[i .. i+3]     */
        add     $32, %r9
        jmp     .Lvec1

.Lsca1:
        cmp     %r11, %r9
        jae     .Lmid
        vmovsd  -8(%rdx,%r9), %xmm0
        vaddsd  (%rdx,%r9),  %xmm0, %xmm0
        vaddsd  8(%rdx,%r9), %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx,%r9)
        add     $8, %r9
        jmp     .Lsca1

        /* -------- second sweep: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 -------- */
.Lmid:
        mov     $8, %r9
.Lvec2:
        cmp     %r8, %r9
        jae     .Lsca2
        vmovupd -8(%rcx,%r9), %ymm0
        vmovupd (%rcx,%r9),  %ymm1
        vmovupd 8(%rcx,%r9), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx,%r9)
        add     $32, %r9
        jmp     .Lvec2

.Lsca2:
        cmp     %r11, %r9
        jae     .Lstep
        vmovsd  -8(%rcx,%r9), %xmm0
        vaddsd  (%rcx,%r9),  %xmm0, %xmm0
        vaddsd  8(%rcx,%r9), %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx,%r9)
        add     $8, %r9
        jmp     .Lsca2

.Lstep:
        dec     %rdi
        jnz     .Louter

.Ldone:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align 8
.Lthree:
        .double 3.0
