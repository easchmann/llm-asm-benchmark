/* ------------------------------------------------------------------
 * void avg3_sweeps(double *w, long reps, double *u, long len);
 *
 * System V AMD64 ABI:  rdi = w, rsi = reps, rdx = u, rcx = len
 *
 * reps rounds of three point averaging:
 *     for i = 1 .. len-2 :  w[i] = (u[i-1] + u[i] + u[i+1]) / 3.0
 *     for i = 1 .. len-2 :  u[i] = (w[i-1] + w[i] + w[i+1]) / 3.0
 *
 * The boundary elements 0 and len-1 of both arrays are never written.
 * The sums are built as (a + b) + c, i.e. exactly the evaluation order of
 * the C expression, and the division is a true IEEE division by 3.0, so
 * the results are bit-for-bit equal to the C version.
 *
 * Inner loops are vectorised over 4 doubles with AVX; a scalar tail covers
 * the remaining 1..3 elements.  Only AVX (VEX encoded) instructions are
 * used, so no SSE/AVX transition penalty is incurred.
 * ------------------------------------------------------------------ */

        .text
        .p2align 4,,15
        .globl  avg3_sweeps
        .type   avg3_sweeps, @function
avg3_sweeps:
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* r12 = w                  */
        movq    %rdx, %r13              /* r13 = u                  */
        leaq    -2(%rcx), %r14          /* r14 = len-2 = #interior  */
        movq    %rsi, %r15              /* r15 = reps remaining     */

        /* four copies of 3.0;  the low lane also serves the scalar tail */
        vmovapd .Ldiv3(%rip), %ymm7

        testq   %r15, %r15
        jle     .Ldone

        .p2align 4
.Lrep:
        /*==============================================================
         * sweep 1 :  w[i] = (u[i-1] + u[i] + u[i+1]) / 3
         *============================================================*/
        leaq    8(%r12), %rdi           /* dest = &w[1]             */
        leaq    8(%r13), %rsi           /* src  = &u[1]             */
        movq    %r14, %rcx              /* remaining elements       */
        cmpq    $4, %rcx
        jl      .Lw_tail

        .p2align 4
.Lw_vec:                                /* 4 elements per iteration */
        vmovupd -8(%rsi), %ymm0         /* u[i-1 .. i+2]            */
        vmovupd  0(%rsi), %ymm1         /* u[i   .. i+3]            */
        vmovupd  8(%rsi), %ymm2         /* u[i+1 .. i+4]            */
        vaddpd   %ymm1, %ymm0, %ymm0    /* (u[i-1] + u[i]) + u[i+1] */
        vaddpd   %ymm2, %ymm0, %ymm0
        vdivpd   %ymm7, %ymm0, %ymm0
        vmovupd  %ymm0, 0(%rdi)         /* w[i .. i+3]              */
        addq    $32, %rdi
        addq    $32, %rsi
        subq    $4, %rcx
        cmpq    $4, %rcx
        jge     .Lw_vec

.Lw_tail:
        testq   %rcx, %rcx
        jle     .Lu_start
.Lw_sca:
        vmovsd  -8(%rsi), %xmm0
        vmovsd   0(%rsi), %xmm1
        vmovsd   8(%rsi), %xmm2
        vaddsd   %xmm1, %xmm0, %xmm0
        vaddsd   %xmm2, %xmm0, %xmm0
        vdivsd   %xmm7, %xmm0, %xmm0
        vmovsd   %xmm0, 0(%rdi)
        addq    $8, %rdi
        addq    $8, %rsi
        subq    $1, %rcx
        jg      .Lw_sca

.Lu_start:
        /*==============================================================
         * sweep 2 :  u[i] = (w[i-1] + w[i] + w[i+1]) / 3
         *============================================================*/
        leaq    8(%r13), %rdi           /* dest = &u[1]             */
        leaq    8(%r12), %rsi           /* src  = &w[1]             */
        movq    %r14, %rcx
        cmpq    $4, %rcx
        jl      .Lu_tail

        .p2align 4
.Lu_vec:
        vmovupd -8(%rsi), %ymm0         /* w[i-1 .. i+2]            */
        vmovupd  0(%rsi), %ymm1         /* w[i   .. i+3]            */
        vmovupd  8(%rsi), %ymm2         /* w[i+1 .. i+4]            */
        vaddpd   %ymm1, %ymm0, %ymm0
        vaddpd   %ymm2, %ymm0, %ymm0
        vdivpd   %ymm7, %ymm0, %ymm0
        vmovupd  %ymm0, 0(%rdi)         /* u[i .. i+3]              */
        addq    $32, %rdi
        addq    $32, %rsi
        subq    $4, %rcx
        cmpq    $4, %rcx
        jge     .Lu_vec

.Lu_tail:
        testq   %rcx, %rcx
        jle     .Lu_done
.Lu_sca:
        vmovsd  -8(%rsi), %xmm0
        vmovsd   0(%rsi), %xmm1
        vmovsd   8(%rsi), %xmm2
        vaddsd   %xmm1, %xmm0, %xmm0
        vaddsd   %xmm2, %xmm0, %xmm0
        vdivsd   %xmm7, %xmm0, %xmm0
        vmovsd   %xmm0, 0(%rdi)
        addq    $8, %rdi
        addq    $8, %rsi
        subq    $1, %rcx
        jg      .Lu_sca

.Lu_done:
        decq    %r15
        jne     .Lrep

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        ret

        .size   avg3_sweeps, .-avg3_sweeps

        .section        .rodata
        .align  32
.Ldiv3:
        .double 3.0, 3.0, 3.0, 3.0

        .section        .note.GNU-stack,"",@progbits
