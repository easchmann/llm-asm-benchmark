/* jacobi1d: void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 *   for (t = 0; t < tsteps; t++) {
 *       for (i = 1; i < n-1; i++) B[i] = (A[i-1]+A[i]+A[i+1]) / 3.0;
 *       for (i = 1; i < n-1; i++) A[i] = (B[i-1]+B[i]+B[i+1]) / 3.0;
 *   }
 *
 * The true IEEE division by 3.0 is used (not a multiply by 1/3) so that the
 * results are bit-identical to the C code.
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

/* ---------------------------------------------------------------------------
 * One sweep: dst[1 .. n-2] = (src[i-1] + src[i] + src[i+1]) / 3.0
 *
 * Uses: rax (index j = i-1), r8 (m = n-2), r9 (vector trip limit)
 * Reads n from rsi, constants from ymm3 (3.0 x4) and xmm4 (3.0).
 * ------------------------------------------------------------------------- */
        .macro  SWEEP src, dst
        mov     %rsi, %r8
        sub     $2, %r8                 /* m = n-2 iterations (m >= 1) */
        xor     %eax, %eax              /* j = 0  (i = j+1)            */
        mov     %r8, %r9
        and     $-4, %r9                /* vector limit = m & ~3       */
        test    %r9, %r9
        jz      2f

        /* ---- 4-wide AVX loop: j = 0,4,8,...  (last j = r9-4) ---- */
        .p2align 4
1:
        vmovupd (\src,%rax,8), %ymm0    /* src[j+0 .. j+3]  = A[i-1..] */
        vmovupd 8(\src,%rax,8), %ymm1   /* src[j+1 .. j+4]  = A[i  ..] */
        vmovupd 16(\src,%rax,8), %ymm2  /* src[j+2 .. j+5]  = A[i+1..] */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0, 8(\dst,%rax,8)   /* dst[j+1 .. j+4]             */
        add     $4, %rax
        cmp     %r9, %rax
        jb      1b

2:
        /* ---- scalar tail: j = r9 .. m-1 ---- */
        cmp     %r8, %rax
        jae     4f
        .p2align 4
3:
        vmovsd  (\src,%rax,8), %xmm0
        vaddsd  8(\src,%rax,8), %xmm0, %xmm0
        vaddsd  16(\src,%rax,8), %xmm0, %xmm0
        vdivsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, 8(\dst,%rax,8)
        add     $1, %rax
        cmp     %r8, %rax
        jb      3b
4:
        .endm

/* ------------------------------------------------------------------------- */
jacobi1d:
        test    %rdi, %rdi
        jle     .Ldone                  /* tsteps <= 0: nothing to do  */
        cmp     $3, %rsi
        jl      .Ldone                  /* n < 3: no interior points   */

        vbroadcastsd .LC3(%rip), %ymm3  /* { 3.0, 3.0, 3.0, 3.0 }      */
        vmovsd  .LC3(%rip), %xmm4       /* 3.0                         */

        .p2align 4
.Ltloop:
        SWEEP   %rdx, %rcx              /* B[] from A[] */
        SWEEP   %rcx, %rdx              /* A[] from B[] */
        sub     $1, %rdi
        jnz     .Ltloop

        vzeroupper
.Ldone:
        ret

        .size   jacobi1d, .-jacobi1d

        .section .rodata.cst8,"aM",@progbits,8
        .align  8
.LC3:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
