/*
 * jacobi2d(tsteps, n, A, B)
 *
 *   long  tsteps   -> %rdi
 *   long  n        -> %rsi
 *   double *A      -> %rdx
 *   double *B      -> %rcx
 *
 *   Repeat tsteps times:
 *       B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j]);
 *       A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j]);
 *   for 1 <= i,j <= n-2 (row-major, stride n).
 *
 *   GNU as, AT&T syntax, x86-64 System V, AVX/AVX2 (no AVX-512).
 */

        .text

/*--------------------------------------------------------------------
 * SWEEP sbase, dbase
 *
 *   One full sweep: for every interior element of dbase write
 *   0.2 * (src[i][j] + left + right + up + down) taken from sbase.
 *
 *   Registers kept for the whole routine : rbx, rbp, r12, r13, r15
 *   Clobbered by the macro               : rax, rcx, rdx, rsi, rdi,
 *                                          r8, r9, r11, (ymm/xmm 0..1)
 *
 *   r12 = 8*n          (row stride in bytes)
 *   r13 = n-2          (interior rows / interior columns)
 *------------------------------------------------------------------*/
        .macro  SWEEP   sbase, dbase

        leaq    (\sbase, %r12), %rsi        /* &src[i=1][0]              */
        leaq    (\dbase, %r12), %rdi        /* &dst[i=1][0]              */
        movq    %r13, %r11                  /* rows left = n-2           */

.Lrow\@:
        leaq    8(%rsi), %rax               /* &src[i  ][1]  (center)    */
        movq    %rax, %rcx
        subq    %r12, %rcx                  /* &src[i-1][1]  (up)        */
        leaq    (%rax, %r12), %rdx          /* &src[i+1][1]  (down)      */
        leaq    8(%rdi), %r8                /* &dst[i  ][1]  (write)     */

        /* ---- 4 columns at a time ------------------------------- */
        movq    %r13, %r9
        shrq    $2, %r9                     /* vector count = (n-2)>>2   */
        testq   %r9, %r9
        je      .Lsca\@

        .p2align 4
.Lvec\@:
        vmovupd (%rax), %ymm0               /* center[j .. j+3]          */
        vmovupd -8(%rax), %ymm1             /* left   [j-1 .. j+2]       */
        vaddpd  %ymm1, %ymm0, %ymm0         /* center + left             */
        vmovupd 8(%rax), %ymm1              /* right  [j+1 .. j+4]       */
        vaddpd  %ymm1, %ymm0, %ymm0         /* + right                   */
        vmovupd (%rcx), %ymm1               /* up                         */
        vaddpd  %ymm1, %ymm0, %ymm0         /* + up                      */
        vmovupd (%rdx), %ymm1               /* down                       */
        vaddpd  %ymm1, %ymm0, %ymm0         /* + down                    */
        vmulpd  .Lc4(%rip), %ymm0, %ymm0    /* * 0.2                     */
        vmovupd %ymm0, (%r8)

        addq    $32, %rax
        addq    $32, %rcx
        addq    $32, %rdx
        addq    $32, %r8
        decq    %r9
        jnz     .Lvec\@

        /* ---- remaining columns (n-2) & 3  ---------------------- */
.Lsca\@:
        movq    %r13, %r9
        andq    $3, %r9
        je      .Lnextr\@

.Lsc\@:
        vmovsd  (%rax), %xmm0               /* center                    */
        vmovsd  -8(%rax), %xmm1             /* left                      */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  8(%rax), %xmm1              /* right                     */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rcx), %xmm1               /* up                        */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rdx), %xmm1               /* down                      */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmulsd  .Lc1(%rip), %xmm0, %xmm0    /* * 0.2                     */
        vmovsd  %xmm0, (%r8)

        addq    $8, %rax
        addq    $8, %rcx
        addq    $8, %rdx
        addq    $8, %r8
        decq    %r9
        jnz     .Lsc\@

        /* ---- next row ------------------------------------------- */
.Lnextr\@:
        addq    %r12, %rsi
        addq    %r12, %rdi
        decq    %r11
        jnz     .Lrow\@

        .endm

/*--------------------------------------------------------------------*/

        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r15

        cmpq    $3, %rsi                    /* need n >= 3               */
        jl      .Ldone
        testq   %rdi, %rdi                  /* need tsteps >= 1          */
        jle     .Ldone

        movq    %rdx, %rbx                  /* A                         */
        movq    %rcx, %rbp                  /* B                         */
        leaq    0(,%rsi,8), %r12            /* row stride = 8*n          */
        leaq    -2(%rsi), %r13              /* interior size = n-2       */
        movq    %rdi, %r15                  /* tsteps                    */

.Lsteps:
        SWEEP   %rbx, %rbp                  /* A -> B                    */
        SWEEP   %rbp, %rbx                  /* B -> A                    */
        decq    %r15
        jnz     .Lsteps

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

/*--------------------------------------------------------------------*/

        .section .rodata
        .align  32
.Lc4:
        .double 0.2, 0.2, 0.2, 0.2
        .align  8
.Lc1:
        .double 0.2
