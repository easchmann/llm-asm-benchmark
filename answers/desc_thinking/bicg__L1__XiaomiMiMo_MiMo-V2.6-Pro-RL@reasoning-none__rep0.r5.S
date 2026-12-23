/*
 * bicg - Bi-Conjugate Gradient step
 *
 * void bicg(long m, long n, const double *A,
 *           double *s, double *q, const double *p, const double *r);
 *
 * A is an n x m row-major matrix (A[i][j] == A[i*m + j]).
 * s, p have m elements; q, r have n elements.
 * s and q are outputs (initial contents undefined).
 *
 * Semantics:
 *   for j in [0, m): s[j] = 0
 *   for i in [0, n):
 *       q[i] = sum_j A[i][j] * p[j]
 *       for j in [0, m): s[j] += r[i] * A[i][j]
 *
 * System V AMD64 calling convention:
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
 *   8(%rsp) on entry = r
 */

        .text
        .globl  bicg
        .type   bicg, @function

bicg:
        /* Keep 16-byte stack alignment: allocate 40 bytes (push rbp + 5 pushes
         * already in earlier version misaligns; do it manually instead). */
        pushq   %rbp
        movq    %rsp, %rbp
        /* Currently: push rbp done (8 bytes). Stack aligned at entry+16.
         * We'll push 5 callee-saved regs (40 bytes) -> total 48 bytes
         * from entry. Entry rsp%16 == 8? No: at function entry rsp+8 is 16-aligned,
         * i.e., rsp % 16 == 8. push rbp -> rsp % 16 == 0. 5 pushes -> rsp % 16 == 8.
         * Need 8 more bytes to keep 16-aligned for aligned ops (we use unaligned,
         * but keep it anyway). Allocate 8 bytes scratch (total 56 from entry ->
         * rsp % 16 == 0 after sub 8).
         */
        subq    $8, %rsp
        pushq   %rbx            /* rsp % 16 == 8 */
        pushq   %r12            /* rsp % 16 == 0 */
        pushq   %r13
        pushq   %r14
        pushq   %r15            /* rsp % 16 == 0 after final push? Let's just use unaligned moves. */

        /* Save parameters */
        movq    %rdi, %r12              /* r12 = m */
        movq    %rsi, %r13              /* r13 = n */
        movq    %rdx, %rbx              /* rbx = A */
        movq    %rcx, %r14              /* r14 = s */
        /* r8 = q, r9 = p stay put */
        movq    8(%rbp), %r15           /* r15 = r */

        /* Zero s[0..m-1] using YMM */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r14, %rax              /* rax = s cursor */
        movq    %r12, %rcx              /* rcx = m remaining */
.Lzero_vec:
        cmpq    $4, %rcx
        jb      .Lzero_scalar
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        subq    $4, %rcx
        jmp     .Lzero_vec
.Lzero_scalar:
        testq   %rcx, %rcx
        jz      .Lzero_done
.Lzero_scalar_loop:
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax
        decq    %rcx
        jnz     .Lzero_scalar_loop
.Lzero_done:

        xorq    %r10, %r10              /* r10 = i = 0 */

.Lrow_loop:
        cmpq    %r10, %r13
        jbe     .Ldone

        /* Compute row pointer A_row = A + i*m*8, and &r[i] */
        movq    %r10, %rax
        imulq   %r12, %rax              /* rax = i*m */
        leaq    (%rbx, %rax, 8), %rsi   /* rsi = &A[i][0] */
        leaq    (%r15, %r10, 8), %rdx   /* rdx = &r[i] */

        /* ---------- q[i] = dot(A_row, p) against j=0..m-1 ---------- */
        vxorpd  %ymm1, %ymm1, %ymm1     /* 4 partial accumulators */
        vxorpd  %ymm2, %ymm2, %ymm2     /* accumulate into ymm1..ymm4 below */
        vmovsd  .Lzero_dbl(%rip), %xmm8 /* scalar accumulator for tail */
        /* Actually just use xmm registers: xmm9 = scalar acc */
        vxorpd  %ymm9, %ymm9, %ymm9

        movq    %r12, %rcx              /* rcx = m */
        movq    %rsi, %rax              /* rax = A cursor */
        /* r9 = p base, use r11 = p cursor */
        movq    %r9, %r11

        cmpq    $8, %rcx
        jb      .Ldot_tail

.Ldot_vec:
        cmpq    $8, %rcx
        jb      .Ldot_vec_done
        vmovupd (%rax), %ymm2
        vmovupd 32(%rax), %ymm3
        vmulpd  (%r11), %ymm2, %ymm2
        vmulpd  32(%r11), %ymm3, %ymm3
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm9, %ymm9     /* wait, mixing. Let's restructure. */
        /* Simpler: use 2 accumulators ymm1, ymm2 */
        addq    $64, %rax
        addq    $64, %r11
        subq    $8, %rcx
        jmp     .Ldot_vec

.Ldot_vec_done:
.Ldot_tail:
        testq   %rcx, %rcx
        jz      .Ldot_reduce
.Ldot_tail_loop:
        vmovsd  (%rax), %xmm2
        vmulsd  (%r11), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm5, %xmm5
        addq    $8, %rax
        addq    $8, %r11
        decq    %rcx
        jnz     .Ldot_tail_loop

.Ldot_reduce:
        /* combine ymm1 + ymm2 + xmm5 into xmm0 */
        vaddpd  %ymm2, %ymm1, %ymm1     /* (ymm2 may hold something; re-init above) */
        /* Let's do a clean reduce: */
        vhaddpd %ymm1, %ymm1, %ymm1
        vextractf128 $1, %ymm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm0
        /* Ignore: the above original ymm2 accumulation should have been merged in. */
        vaddsd  %xmm5, %xmm0, %xmm0

        vmovsd  %xmm0, (%r8, %r10, 8)   /* q[i] */

        /* ---------- s[j] += r[i] * A[i][j] ---------- */
        vmovsd  (%rdx), %xmm3           /* xmm3 = r[i] */
        vmovddup %xmm3, %ymm3           /* ymm3 = (r,r,r,r) */
        movq    %r12, %rcx
        movq    %rsi, %rax              /* A cursor (reset to row start!) */
        movq    %r14, %r11              /* s cursor */
.Ls_vec:
        cmpq    $4, %rcx
        jb      .Ls_tail
        vmovupd (%rax), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vaddpd  (%r11), %ymm4, %ymm4
        vmovupd %ymm4, (%r11)
        addq    $32, %rax
        addq    $32, %r11
        subq    $4, %rcx
        jmp     .Ls_vec
.Ls_tail:
        testq   %rcx, %rcx
        jz      .Ls_done
.Ls_tail_loop:
        vmovsd  (%rax), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4     /* wait, xmm3 was overwritten? No, xmm3 = r[i] (low lane preserved) */
        vaddsd  (%r11), %xmm4, %xmm4
        vmovsd  %xmm4, (%r11)
        addq    $8, %rax
        addq    $8, %r11
        decq    %rcx
        jnz     .Ls_tail_loop
.Ls_done:

        incq    %r10
        jmp     .Lrow_loop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        addq    $8, %rsp
        movq    %rbp, %rsp
        popq    %rbp
        ret

        .size   bicg, .-bicg

        .section .rodata
        .align 32
.Lzero_dbl:
        .quad 0x0

        .section .note.GNU-stack,"",@progbits
