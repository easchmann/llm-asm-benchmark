/* jacobi1d: 1-D Jacobi stencil, AVX/AVX2, System V AMD64 ABI
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * repeat tsteps times:
 *   for i in 1..n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *   for i in 1..n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * call-id: 744172
 */

        .section .rodata
        .align  8
.Lthree:
        .quad   0x4008000000000000      /* 3.0 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

/* One sweep: dst[i] = (src[i-1]+src[i]+src[i+1])/3 for i = 1 .. n-2
 * Uses: rax (index j = i-1, runs 0..count-1), r11 (scratch bound)
 * Needs: r8 = count = n-2, ymm15 = { 3.0, 3.0, 3.0, 3.0 }
 * Clobbers ymm0, ymm1.
 */
        .macro  PASS src, dst
        xorl    %eax, %eax
        movq    %r8, %r11
        andq    $-8, %r11               /* count rounded down to multiple of 8 */
        jz      2f
        .align  16
1:                                      /* 8 elements per iteration */
        vmovupd (\src,%rax,8), %ymm0            /* src[j+0 .. j+3]  (= A[i-1]) */
        vaddpd  8(\src,%rax,8), %ymm0, %ymm0    /* + src[j+1 .. ]   (= A[i])   */
        vaddpd  16(\src,%rax,8), %ymm0, %ymm0   /* + src[j+2 .. ]   (= A[i+1]) */
        vmovupd 32(\src,%rax,8), %ymm1
        vaddpd  40(\src,%rax,8), %ymm1, %ymm1
        vaddpd  48(\src,%rax,8), %ymm1, %ymm1
        vdivpd  %ymm15, %ymm0, %ymm0
        vdivpd  %ymm15, %ymm1, %ymm1
        vmovupd %ymm0, 8(\dst,%rax,8)           /* dst[j+1 .. j+4]  (= B[i])   */
        vmovupd %ymm1, 40(\dst,%rax,8)
        addq    $8, %rax
        cmpq    %r11, %rax
        jb      1b
2:
        movq    %r8, %r11
        andq    $-4, %r11               /* count rounded down to multiple of 4 */
        cmpq    %r11, %rax
        jae     4f
3:                                      /* 4 elements per iteration */
        vmovupd (\src,%rax,8), %ymm0
        vaddpd  8(\src,%rax,8), %ymm0, %ymm0
        vaddpd  16(\src,%rax,8), %ymm0, %ymm0
        vdivpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, 8(\dst,%rax,8)
        addq    $4, %rax
        cmpq    %r11, %rax
        jb      3b
4:
        cmpq    %r8, %rax
        jae     6f
5:                                      /* scalar tail */
        vmovsd  (\src,%rax,8), %xmm0
        vaddsd  8(\src,%rax,8), %xmm0, %xmm0
        vaddsd  16(\src,%rax,8), %xmm0, %xmm0
        vdivsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, 8(\dst,%rax,8)
        addq    $1, %rax
        cmpq    %r8, %rax
        jb      5b
6:
        .endm

jacobi1d:
        testq   %rdi, %rdi              /* tsteps <= 0 -> nothing to do */
        jle     .Lret
        cmpq    $3, %rsi                /* n < 3 -> no interior points   */
        jl      .Lret

        movq    %rsi, %r8
        subq    $2, %r8                 /* count = n - 2  (>= 1) */

        vbroadcastsd .Lthree(%rip), %ymm15

        .align  16
.Ltloop:
        PASS    %rdx, %rcx              /* B[i] <- stencil(A) */
        PASS    %rcx, %rdx              /* A[i] <- stencil(B) */
        subq    $1, %rdi
        jnz     .Ltloop

        vzeroupper
.Lret:
        ret

        .size   jacobi1d, .-jacobi1d
        .section .note.GNU-stack,"",@progbits
