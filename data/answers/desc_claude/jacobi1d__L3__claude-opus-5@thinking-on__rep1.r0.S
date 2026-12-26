/* jacobi1d: void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   for (t = 0; t < tsteps; t++) {
 *       for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *       for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *   }
 *
 * System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * A and B do not overlap, so each sweep is fully vectorizable.
 * The summation order ((x[i-1] + x[i]) + x[i+1]) and the true division by
 * 3.0 are preserved exactly, so results are bit-identical to the scalar
 * reference.
 */

        .text

/* One sweep: dst[1 .. m] = (src[0..] + src[1..] + src[2..]) / 3
 * with m = n-2 held in %r9.  Clobbers %rax, %r10, %ymm0, %ymm1.
 * %ymm3 must hold { 3.0, 3.0, 3.0, 3.0 }.
 */
        .macro  SWEEP src, dst
        xor     %eax, %eax              /* i = 0 */
        mov     %r9, %r10
        sub     $8, %r10                /* m - 8 */
        js      3f                      /* fewer than 8 elements */

        /* --- main loop: 8 elements (two 256-bit vectors) per iteration --- */
1:
        vmovupd   (\src,%rax,8), %ymm0
        vaddpd   8(\src,%rax,8), %ymm0, %ymm0
        vaddpd  16(\src,%rax,8), %ymm0, %ymm0
        vmovupd 32(\src,%rax,8), %ymm1
        vaddpd  40(\src,%rax,8), %ymm1, %ymm1
        vaddpd  48(\src,%rax,8), %ymm1, %ymm1
        vdivpd  %ymm3, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm1, %ymm1
        vmovupd %ymm0,  8(\dst,%rax,8)
        vmovupd %ymm1, 40(\dst,%rax,8)
        add     $8, %rax
        cmp     %r10, %rax
        jbe     1b

        /* --- 4-element vector tail --- */
3:
        mov     %r9, %r10
        sub     $4, %r10                /* m - 4 */
        js      5f
        cmp     %r10, %rax
        ja      5f
4:
        vmovupd   (\src,%rax,8), %ymm0
        vaddpd   8(\src,%rax,8), %ymm0, %ymm0
        vaddpd  16(\src,%rax,8), %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, 8(\dst,%rax,8)
        add     $4, %rax
        cmp     %r10, %rax
        jbe     4b

        /* --- scalar tail --- */
5:
        cmp     %r9, %rax
        jae     7f
6:
        vmovsd    (\src,%rax,8), %xmm0
        vaddsd   8(\src,%rax,8), %xmm0, %xmm0
        vaddsd  16(\src,%rax,8), %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, 8(\dst,%rax,8)
        add     $1, %rax
        cmp     %r9, %rax
        jb      6b
7:
        .endm

        .globl  jacobi1d
        .type   jacobi1d, @function
jacobi1d:
        .cfi_startproc

        test    %rdi, %rdi              /* tsteps <= 0 -> nothing to do */
        jle     .Lret

        mov     %rsi, %r9
        sub     $2, %r9                 /* m = n - 2  (interior count) */
        jle     .Lret                   /* n <= 2 -> no interior points */

        vbroadcastsd .LC3(%rip), %ymm3  /* ymm3 = {3,3,3,3} */

.Louter:
        SWEEP   %rdx, %rcx              /* B[1..m] from A */
        SWEEP   %rcx, %rdx              /* A[1..m] from B */
        dec     %rdi
        jnz     .Louter

        vzeroupper
.Lret:
        ret
        .cfi_endproc
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align  8
.LC3:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
