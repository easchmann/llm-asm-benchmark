/*
 * void jacobi1d(long tsteps, long n, double *A, double *B);
 *
 * System V AMD64 ABI:
 *   %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
 *
 * Semantics (tsteps times):
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0     for i = 1 .. n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0     for i = 1 .. n-2
 * Elements 0 and n-1 of both arrays are never touched.
 *
 * The additions are performed left-to-right exactly as in the C expression
 * ((A[i-1] + A[i]) + A[i+1]), and the division is a true IEEE division by
 * 3.0 (not a reciprocal multiply), so results match the scalar reference.
 *
 * Vectorised with AVX2 (256 bit), 4 elements per vector; a scalar tail of
 * 0..3 elements handles the remainder.  Only VEX-encoded SIMD is used, and
 * vzeroupper is executed before returning.
 *
 * Register map inside the function:
 *   r12 = tsteps, r13 = n, r14 = A, r15 = B
 *   r9  = (n-2)/4   (number of AVX vectors per sweep)
 *   rbx = (n-2)%4   (scalar tail count per sweep)
 *   rax = running source pointer (points at A[i], i starts at 1)
 *   rdx = running destination pointer
 *   rcx = loop counter
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* r12 = tsteps                */
        movq    %rsi, %r13              /* r13 = n                     */
        movq    %rdx, %r14              /* r14 = A                     */
        movq    %rcx, %r15              /* r15 = B                     */

        leaq    -2(%r13), %rax          /* rax = n-2 = # interior elems*/
        movq    %rax, %r9               /* r9  = (n-2) / 4             */
        shrq    $2, %r9
        andl    $3, %eax                /* rax = (n-2) % 4             */
        movq    %rax, %rbx              /* rbx = scalar tail count     */

.Ltsteps:
        /*
         * ---------- sweep 1 : B[i] = (A[i-1]+A[i]+A[i+1])/3 ----------
         * rax walks the centre element of A (index i, i from 1)
         * rdx walks the corresponding element of B
         */
        leaq    8(%r14), %rax           /* centre pointer = A + 1      */
        leaq    8(%r15), %rdx           /* dest pointer   = B + 1      */
        movq    %r9, %rcx
        testq   %rcx, %rcx
        jz      .Ls1_vec_done
.Ls1_vec:
        vmovupd -8(%rax), %ymm0         /* ymm0 = A[i-1 .. i+2]        */
        vmovupd 0(%rax),  %ymm1         /* ymm1 = A[i   .. i+3]        */
        vmovupd 8(%rax),  %ymm2         /* ymm2 = A[i+1 .. i+4]        */
        vaddpd  %ymm1, %ymm0, %ymm0     /* ymm0 = left + centre        */
        vaddpd  %ymm2, %ymm0, %ymm0     /* ymm0 = (left+centre)+right  */
        vdivpd  .Lthree(%rip), %ymm0, %ymm0
        vmovupd %ymm0, 0(%rdx)
        addq    $32, %rax
        addq    $32, %rdx
        decq    %rcx
        jnz     .Ls1_vec
.Ls1_vec_done:

        movq    %rbx, %rcx
        testq   %rcx, %rcx
        jz      .Ls1_scal_done
.Ls1_scal:
        vmovsd  -8(%rax), %xmm0         /* A[i-1]                      */
        vaddsd  0(%rax), %xmm0, %xmm0   /* + A[i]                      */
        vaddsd  8(%rax), %xmm0, %xmm0   /* + A[i+1]                    */
        vdivsd  .Lthree(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, 0(%rdx)
        addq    $8, %rax
        addq    $8, %rdx
        decq    %rcx
        jnz     .Ls1_scal
.Ls1_scal_done:

        /*
         * ---------- sweep 2 : A[i] = (B[i-1]+B[i]+B[i+1])/3 ----------
         */
        leaq    8(%r15), %rax           /* centre pointer = B + 1      */
        leaq    8(%r14), %rdx           /* dest pointer   = A + 1      */
        movq    %r9, %rcx
        testq   %rcx, %rcx
        jz      .Ls2_vec_done
.Ls2_vec:
        vmovupd -8(%rax), %ymm0
        vmovupd 0(%rax),  %ymm1
        vmovupd 8(%rax),  %ymm2
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vdivpd  .Lthree(%rip), %ymm0, %ymm0
        vmovupd %ymm0, 0(%rdx)
        addq    $32, %rax
        addq    $32, %rdx
        decq    %rcx
        jnz     .Ls2_vec
.Ls2_vec_done:

        movq    %rbx, %rcx
        testq   %rcx, %rcx
        jz      .Ls2_scal_done
.Ls2_scal:
        vmovsd  -8(%rax), %xmm0
        vaddsd  0(%rax), %xmm0, %xmm0
        vaddsd  8(%rax), %xmm0, %xmm0
        vdivsd  .Lthree(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, 0(%rdx)
        addq    $8, %rax
        addq    $8, %rdx
        decq    %rcx
        jnz     .Ls2_scal
.Ls2_scal_done:

        decq    %r12
        jnz     .Ltsteps

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi1d, .-jacobi1d

        /*
         * Constant 3.0 : first double used by vdivsd, all four doubles
         * used by vdivpd.  32 byte aligned so the ymm load is aligned.
         */
        .section .rodata
        .p2align 5
.Lthree:
        .double 3.0
        .double 3.0
        .double 3.0
        .double 3.0

        .section .note.GNU-stack,"",@progbits
