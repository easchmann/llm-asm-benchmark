/* jacobi1d: void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * repeat tsteps times:
 *   for i in 1..n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *   for i in 1..n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * Arithmetic order is kept identical to the C version:
 *   ((s[i-1] + s[i]) + s[i+1]) / 3.0   with a true double division.
 */

        .text

/* One sweep: for j = 0 .. m-1 :  dst[1+j] = ((src[j] + src[j+1]) + src[j+2]) / 3
 *   \src = base pointer of source array
 *   \dst = base pointer of destination array
 *   %r9  = m  (= n-2, >= 1)   -- preserved
 *   %ymm3 = { 3.0, 3.0, 3.0, 3.0 }
 *   clobbers: rax, r10, ymm0, ymm1, ymm2, ymm4, ymm5, ymm6
 */
        .macro  JPASS src, dst
        xorq    %rax, %rax              /* j = 0 */

        movq    %r9, %r10
        andq    $-8, %r10               /* count rounded down to multiple of 8 */
        jz      2f
1:      /* 8 doubles per iteration */
        vmovupd (\src,%rax,8), %ymm0            /* s[j   .. j+3] */
        vmovupd 8(\src,%rax,8), %ymm1           /* s[j+1 .. j+4] */
        vmovupd 16(\src,%rax,8), %ymm2          /* s[j+2 .. j+5] */
        vmovupd 32(\src,%rax,8), %ymm4          /* s[j+4 .. j+7] */
        vmovupd 40(\src,%rax,8), %ymm5          /* s[j+5 .. j+8] */
        vmovupd 48(\src,%rax,8), %ymm6          /* s[j+6 .. j+9] */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm6, %ymm4, %ymm4
        vdivpd  %ymm3, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm0, 8(\dst,%rax,8)
        vmovupd %ymm4, 40(\dst,%rax,8)
        addq    $8, %rax
        cmpq    %r10, %rax
        jb      1b

2:      movq    %r9, %r10
        andq    $-4, %r10               /* count rounded down to multiple of 4 */
        cmpq    %r10, %rax
        jae     4f
3:      /* 4 doubles per iteration */
        vmovupd (\src,%rax,8), %ymm0
        vmovupd 8(\src,%rax,8), %ymm1
        vmovupd 16(\src,%rax,8), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, 8(\dst,%rax,8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jb      3b

4:      cmpq    %r9, %rax
        jae     6f
5:      /* scalar tail */
        vmovsd  (\src,%rax,8), %xmm0
        vaddsd  8(\src,%rax,8), %xmm0, %xmm0
        vaddsd  16(\src,%rax,8), %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, 8(\dst,%rax,8)
        addq    $1, %rax
        cmpq    %r9, %rax
        jb      5b
6:
        .endm

        .globl  jacobi1d
        .type   jacobi1d, @function
        .align  16
jacobi1d:
        movq    %rdi, %r8               /* tsteps */
        movq    %rsi, %r9
        subq    $2, %r9                 /* m = n - 2  (>= 1) */
        jle     .Ldone                  /* defensive: nothing to do */

        testq   %r8, %r8
        jle     .Ldone

        vbroadcastsd .LC3(%rip), %ymm3  /* { 3.0, 3.0, 3.0, 3.0 } */

        .align  16
.Ltloop:
        JPASS   %rdx, %rcx              /* B[i] <- (A[i-1]+A[i]+A[i+1])/3 */
        JPASS   %rcx, %rdx              /* A[i] <- (B[i-1]+B[i]+B[i+1])/3 */
        decq    %r8
        jnz     .Ltloop

        vzeroupper
.Ldone:
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align  8
.LC3:   .quad   0x4008000000000000      /* 3.0 */

        .section .note.GNU-stack,"",@progbits
