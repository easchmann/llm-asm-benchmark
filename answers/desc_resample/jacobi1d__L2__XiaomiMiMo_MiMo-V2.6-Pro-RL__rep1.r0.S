/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 *   for (t = 0; t < tsteps; t++) {
 *       for (i = 1; i <= n-2; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3;
 *       for (i = 1; i <= n-2; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3;
 *   }
 *
 * Register map (System V ABI; no callee-saved register is modified):
 *   rdi = tsteps -> r11   rsi = n -> r10   rdx = A -> r8   rcx = B -> r9
 *   ymm0 = {3.0,3.0,3.0,3.0}
 *   rsi/rdi = running source / destination pointers inside a sweep
 *   rax = vector chunk count, rcx = scalar tail count
 */

        .text

/* ---------------------------------------------------------------
 * SWEEP SRC, DST :  DST[i] = (SRC[i-1] + SRC[i] + SRC[i+1]) / 3
 *                   for i = 1 .. n-2      (uses rax,rcx,rsi,rdi,ymm1-3)
 * --------------------------------------------------------------- */
        .macro  SWEEP   SRC, DST
        movq    \SRC, %rsi              /* source base                            */
        movq    \DST, %rdi              /* destination base                       */
        movq    %r10, %rcx
        subq    $2, %rcx                /* m = n-2 interior elements              */
        movq    %rcx, %rax
        shrq    $2, %rax                /* q = m/4 full 4-wide chunks             */
        andq    $3, %rcx                /* r = m%4 scalar tail                    */
        testq   %rax, %rax
        jz      .Lstail\@

        .p2align 4
.Lvec\@:
        vmovupd (%rsi), %ymm1           /* SRC[j .. j+3]                          */
        vmovupd 8(%rsi), %ymm2          /* SRC[j+1 .. j+4]                        */
        vmovupd 16(%rsi), %ymm3         /* SRC[j+2 .. j+5]                        */
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1
        vdivpd  %ymm0, %ymm1, %ymm1     /* / 3                                    */
        vmovupd %ymm1, 8(%rdi)          /* DST[j+1 .. j+4]                        */
        addq    $32, %rsi
        addq    $32, %rdi
        decq    %rax
        jnz     .Lvec\@

.Lstail\@:
        testq   %rcx, %rcx
        jz      .Lsend\@

        .p2align 4
.Lscal\@:
        vmovsd  (%rsi), %xmm1
        vmovsd  8(%rsi), %xmm2
        vmovsd  16(%rsi), %xmm3
        vaddsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm3, %xmm1, %xmm1
        vdivsd  %xmm0, %xmm1, %xmm1     /* / 3                                    */
        vmovsd  %xmm1, 8(%rdi)
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %rcx
        jnz     .Lscal\@

.Lsend\@:
        .endm

/* ---------------------------------------------------------------
 * jacobi1d
 * --------------------------------------------------------------- */
        .p2align 4
        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        movq    %rdi, %r11              /* tsteps                                 */
        movq    %rsi, %r10              /* n                                      */
        movq    %rdx, %r8               /* A                                      */
        movq    %rcx, %r9               /* B                                      */
        vbroadcastsd .Lthree(%rip), %ymm0

        .p2align 4
.Ltime:
        testq   %r11, %r11
        jz      .Ldone
        decq    %r11
        SWEEP   %r8, %r9                /* B[i] = (A[i-1]+A[i]+A[i+1]) / 3        */
        SWEEP   %r9, %r8                /* A[i] = (B[i-1]+B[i]+B[i+1]) / 3        */
        jmp     .Ltime

.Ldone:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .p2align 5
.Lthree:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
