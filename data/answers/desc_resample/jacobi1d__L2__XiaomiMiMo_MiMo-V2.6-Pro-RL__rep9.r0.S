/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * For every tstep:
 *      B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for i = 1 .. n-2
 *      A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for i = 1 .. n-2
 *
 * The two updates per tstep are completely symmetric (in -> out), so the
 * kernel runs 2*tsteps identical "passes", swapping the in/out pointers after
 * each one.  Element 0 and n-1 of both arrays are never stored to; they are
 * only read (allowed by the specification).  All loads/stores are unaligned
 * AVX 256-bit accesses (4 doubles) plus an SSE scalar tail (<= 3 elements).
 * Only caller-saved registers are used, there is no stack frame and no calls.
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 5
jacobi1d:
        leaq    (%rdi,%rdi), %rax          /* passes = 2 * tsteps           */
        leaq    -2(%rsi), %rsi             /* m = n - 2 interior points     */
        movq    %rdx, %r11                 /* in  = A                       */
        movq    %rcx, %r10                 /* out = B                       */
        vmovupd .LC0(%rip), %ymm8          /* ymm8 = [3,3,3,3]              */
        vmovsd  .LC0(%rip), %xmm9          /* xmm9 = 3.0                    */
        testq   %rax, %rax
        je      .Ldone

        .p2align 5
.Lpass:
        movq    %rsi, %r8                  /* elements remaining in pass    */
        movl    $8, %r9d                   /* byte offset of i = 1          */
        cmpq    $8, %r8
        jb      .Lvec4

        .p2align 5
.Lvec8:
        /* ---- 4-wide block at i -------------------------------------- */
        vmovupd -8(%r11,%r9), %ymm0        /* in[i-1 .. i+2]                */
        vmovupd  0(%r11,%r9), %ymm1        /* in[i   .. i+3]                */
        vmovupd  8(%r11,%r9), %ymm2        /* in[i+1 .. i+4]                */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0        /* (in[i-1]+in[i])+in[i+1]       */
        vdivpd  %ymm8, %ymm0, %ymm0
        vmovupd %ymm0,  0(%r10,%r9)        /* out[i .. i+3]                 */

        /* ---- 4-wide block at i+4 ------------------------------------ */
        vmovupd 24(%r11,%r9), %ymm3        /* in[i+3 .. i+6]                */
        vmovupd 32(%r11,%r9), %ymm4        /* in[i+4 .. i+7]                */
        vmovupd 40(%r11,%r9), %ymm5        /* in[i+5 .. i+8]                */
        vaddpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm5, %ymm3, %ymm3
        vdivpd  %ymm8, %ymm3, %ymm3
        vmovupd %ymm3, 32(%r10,%r9)        /* out[i+4 .. i+7]               */

        addq    $64, %r9
        subq    $8, %r8
        cmpq    $8, %r8
        jae     .Lvec8

        .p2align 5
.Lvec4:
        cmpq    $4, %r8
        jb      .Lscalar
        vmovupd -8(%r11,%r9), %ymm0
        vmovupd  0(%r11,%r9), %ymm1
        vmovupd  8(%r11,%r9), %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  %ymm8, %ymm0, %ymm0
        vmovupd %ymm0,  0(%r10,%r9)
        addq    $32, %r9
        subq    $4, %r8
        jmp     .Lvec4

        .p2align 5
.Lscalar:                                   /* at most 3 elements left      */
        testq   %r8, %r8
        jz      .Lpass_done
.Lscal:
        vmovsd  -8(%r11,%r9), %xmm0
        vaddsd   0(%r11,%r9), %xmm0, %xmm0
        vaddsd   8(%r11,%r9), %xmm0, %xmm0
        vdivsd  %xmm9, %xmm0, %xmm0
        vmovsd  %xmm0,  0(%r10,%r9)
        addq    $8, %r9
        decq    %r8
        jnz     .Lscal

.Lpass_done:
        xchgq   %r10, %r11                 /* swap in/out for next pass     */
        subq    $1, %rax
        jne     .Lpass

.Ldone:
        vzeroupper
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align 32
.LC0:
        .double 3.0
        .double 3.0
        .double 3.0
        .double 3.0

        .section .note.GNU-stack,"",@progbits
