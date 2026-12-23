/*
 * heat3d(long tsteps, long n, double *A, double *B)
 *
 * x86-64 / GNU assembler (AT&T) / System V AMD64 ABI
 * Uses AVX (256-bit, 4 doubles) for the main loops and scalar SSE2 (AVX-encoded)
 * for the k remainder.  Leaf function: no calls, no external dependencies.
 *
 * Layout: element (i,j,k) sits at index (i*n + j)*n + k
 *   k-stride = 8 bytes (constant)
 *   j-stride = 8*n        (register %r15)
 *   i-stride = 8*n*n      (register %r14)
 *
 * The two sweeps inside one tstep (A->B then B->A) are identical except for the
 * role of the two pointers, so a single sweep body is run 2*tsteps times with the
 * source/destination roles exchanged after every sweep.  The arithmetic order is
 * kept bit-identical to the C expression and no FMA is used.
 */

        .text
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                /* keep %rsp 16-byte aligned */

        /* arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B */
        movq    %rdx, %r12              /* src base = A */
        movq    %rcx, %r13              /* dst base = B */

        testq   %rdi, %rdi              /* tsteps <= 0 -> nothing to do */
        jle     .Ldone

        addq    %rdi, %rdi              /* 2 * tsteps */
        movq    %rdi, %rbp              /* sweep counter (callee saved) */

        leaq    -2(%rsi), %rbx          /* t = n - 2 (interior extent) */
        movq    %rsi, %r15
        shlq    $3, %r15                /* j_str = 8*n */
        movq    %r15, %r14
        imulq   %rsi, %r14              /* i_str = 8*n*n */

        movq    %r14, %rdx
        negq    %rdx                    /* -i_str */
        movq    %r15, %rsi
        negq    %rsi                    /* -j_str */

        vbroadcastsd .LC0(%rip), %ymm0  /* 0.125 x 4 lanes */
        vmovsd  .LC0(%rip), %xmm6       /* 0.125 (scalar tail) */

        /* register map (steady state):
         *   rbx = n-2      r12 = src      r13 = dst     r14 = i_str
         *   r15 = j_str    rbp = sweeps   rcx = delta = dst - src
         *   rdx = -i_str   rsi = -j_str   rax = p (running source address)
         *   r11 = source row start (i,j,0)   r10 = i counter  r9 = j counter
         *   rdi = vector count for the row   r8 = scalar tail count
         */
.Lsweep:
        movq    %r13, %rcx
        subq    %r12, %rcx              /* delta = dst - src */
        leaq    (%r12,%r14,1), %r11
        addq    %r15, %r11              /* row (1,1,=0) start */
        movq    %rbx, %r10              /* i = 1 .. n-2 */

.Li:
        movq    %rbx, %r9               /* j = 1 .. n-2 */

.Lj:
        leaq    8(%r11), %rax           /* p = (i,j,k=1) */
        movq    %rbx, %rdi
        shrq    $2, %rdi                /* numv = (n-2) >> 2 */
        movq    %rbx, %r8
        andq    $3, %r8                 /* ntail = (n-2) & 3 */

        testq   %rdi, %rdi
        je      .Lno_vec

/* ---- vector part: 4 doubles of k per iteration ------------------------- */
.Lvec:
        vmovupd (%rax), %ymm2           /* c */
        vaddpd  %ymm2, %ymm2, %ymm3     /* 2*c (exact) */

        vmovupd (%rax,%r14,1), %ymm4    /* c(i+1) */
        vsubpd  %ymm3, %ymm4, %ymm4     /* (c(i+1) - 2c) */
        vmovupd (%rax,%rdx,1), %ymm5    /* c(i-1) */
        vaddpd  %ymm5, %ymm4, %ymm4     /* + c(i-1) */
        vmulpd  %ymm0, %ymm4, %ymm4     /* * 0.125 */
        vaddpd  %ymm4, %ymm2, %ymm1     /* c + 0.125*d_i */

        vmovupd (%rax,%r15,1), %ymm4    /* c(j+1) */
        vsubpd  %ymm3, %ymm4, %ymm4
        vmovupd (%rax,%rsi,1), %ymm5    /* c(j-1) */
        vaddpd  %ymm5, %ymm4, %ymm4
        vmulpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1     /* += 0.125*d_j */

        vmovupd 8(%rax), %ymm4          /* c(k+1) */
        vsubpd  %ymm3, %ymm4, %ymm4
        vmovupd -8(%rax), %ymm5         /* c(k-1) */
        vaddpd  %ymm5, %ymm4, %ymm4
        vmulpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1     /* += 0.125*d_k */

        vmovupd %ymm1, (%rax,%rcx,1)    /* dst */
        addq    $32, %rax               /* k += 4 */
        decq    %rdi
        jnz     .Lvec

.Lno_vec:
        testq   %r8, %r8
        je      .Lno_tail

/* ---- scalar tail: remaining 0..3 k values ------------------------------ */
.Lsca:
        vmovsd  (%rax), %xmm1           /* c */
        vaddsd  %xmm1, %xmm1, %xmm2     /* 2*c */

        vmovsd  (%rax,%r14,1), %xmm3
        vsubsd  %xmm2, %xmm3, %xmm3
        vmovsd  (%rax,%rdx,1), %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3     /* d_i */
        vmulsd  %xmm6, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm1, %xmm4     /* c + 0.125*d_i */

        vmovsd  (%rax,%r15,1), %xmm3
        vsubsd  %xmm2, %xmm3, %xmm3
        vmovsd  (%rax,%rsi,1), %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3     /* d_j */
        vmulsd  %xmm6, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm4, %xmm4     /* += 0.125*d_j */

        vmovsd  8(%rax), %xmm3
        vsubsd  %xmm2, %xmm3, %xmm3
        vmovsd  -8(%rax), %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3     /* d_k */
        vmulsd  %xmm6, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm4, %xmm4     /* += 0.125*d_k */

        vmovsd  %xmm4, (%rax,%rcx,1)    /* dst */
        addq    $8, %rax                /* k += 1 */
        decq    %r8
        jnz     .Lsca

.Lno_tail:
        addq    %r15, %r11              /* next row: (i, j+1, 0) */
        decq    %r9
        jnz     .Lj

/* r11 now points at (i, n-1, 0); + 2*j_str moves it to (i+1, 1, 0) */
        leaq    (%r11,%r15,2), %r11
        decq    %r10
        jnz     .Li

        xchgq   %r12, %r13              /* swap src <-> dst */
        decq    %rbp
        jnz     .Lsweep

.Ldone:
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .align  8
.LC0:
        .double 0.125
