/*
 * x86-64 assembly implementation of the BiCG kernel:
 *
 * void bicg(long m, long n,
 *           const double *A,
 *           double *s, double *q,
 *           const double *p, const double *r)
 *
 * Computes:
 *   s = A^T * r   (size m)
 *   q = A * p     (size n)
 *
 * A is n x m row-major. System V AMD64 ABI.
 * SSE2 / AVX / AVX2 only, no AVX-512, no library calls.
 */

.file   "bicg.S"
.text
.balign 32
.globl  bicg
.type   bicg,@function

/* -------------------------------------------------------------
 * Register map on entry (System V AMD64 ABI):
 *   RDI = m        (columns of A, length of s / p)
 *   RSI = n        (rows    of A, length of q / r)
 *   RDX = A        (const double *, n*m elements, row-major)
 *   RCX = s        (double *,       m elements, output)
 *   R8  = q        (double *,       n elements, output)
 *   R9  = p        (const double *, m elements)
 *   [RSP+8] = r    (const double *, n elements)
 * ------------------------------------------------------------ */
bicg:
        /* ---- prologue: save callee-saved regs we will clobber ---- */
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---- copy arguments to stable registers ---- */
        movq    %rdi, %r15        /* r15 = m */
        movq    %rsi, %r14        /* r14 = n */
        movq    %rdx, %r13        /* r13 = A */
        movq    %rcx, %r12        /* r12 = s */
        movq    %r8,  %rbx        /* rbx = q */
        movq    %r9,  %rbp        /* rbp = p */
        movq    56(%rsp), %r11    /* r11 = r (6 pushes * 8 = 48 offset, 7th arg at entry RSP+48, current RSP = entry-48 -> offset 56) */

        /* ---------------------------------------------------------
         * Phase 1: q = A * p   (size n)
         * Row-wise: for each row i, q[i] = dot(A[i,:], p)
         * -------------------------------------------------------- */
        /* zero q[0..n-1] */
        vxorpd  %ymm0, %ymm0, %ymm0
        testq   %r14, %r14
        jz      .L_q_done
        movq    %r14, %rcx        /* rcx = n */
        movq    %rbx, %rdi        /* rdi = q */
.L_q_zero_vec:
        cmpq    $4, %rcx
        jb      .L_q_zero_scalar
        vmovapd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rcx
        jmp     .L_q_zero_vec
.L_q_zero_scalar:
        testq   %rcx, %rcx
        jz      .L_q_done
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rcx
        jmp     .L_q_zero_scalar
.L_q_done:

        /* Accumulate q[i] = dot(A[i,:], p) for each row i */
        testq   %r14, %r14
        jz      .L_phase1_done
        movq    %r14, %rcx        /* rcx = n (rows) */
        movq    %r13, %rsi        /* rsi = A (row 0) */
        movq    %rbx, %rdi        /* rdi = q */
        movq    %rbp, %r8         /* r8 = p (base) */
        movq    %r15, %r9         /* r9 = m */
.L_q_row_loop:
        /* Process one row: dot product of A[row] (len m) and p (len m) */
        vxorpd  %ymm1, %ymm1, %ymm1       /* accumulator */
        testq   %r9, %r9
        jz      .L_q_row_hadd
        movq    %r9, %r10         /* r10 = m */
        movq    %rsi, %r11        /* r11 = A row pointer */
        movq    %r8, %rdx         /* rdx = p pointer */
.L_q_dot_vec:
        cmpq    $4, %r10
        jb      .L_q_dot_scalar
        vmovapd (%r11), %ymm2     /* load A */
        vmovapd (%rdx), %ymm3     /* load p */
        vfmadd231pd %ymm2, %ymm3, %ymm1  /* ymm1 += ymm2 * ymm3 */
        addq    $32, %r11
        addq    $32, %rdx
        subq    $4, %r10
        jmp     .L_q_dot_vec
.L_q_dot_scalar:
        testq   %r10, %r10
        jz      .L_q_row_hadd
        vmovsd  (%r11), %xmm2
        vmovsd  (%rdx), %xmm3
        vfmadd231sd %xmm2, %xmm3, %xmm1  /* xmm1[0] += ... */
        addq    $8, %r11
        addq    $8, %rdx
        decq    %r10
        jmp     .L_q_dot_scalar
.L_q_row_hadd:
        /* Horizontal sum of ymm1 (4 doubles) -> scalar */
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm1, %xmm2, %xmm1
        vhaddpd %xmm1, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi)
        /* Next row */
        addq    $8, %rdi          /* q++ */
        addq    %r15, %rsi        /* A += m (next row) */
        decq    %rcx
        jnz     .L_q_row_loop
.L_phase1_done:

        /* ---------------------------------------------------------
         * Phase 2: s = A^T * r   (size m)
         * Row-wise accumulation: s += r[i] * A[i,:] for each row i
         * -------------------------------------------------------- */
        /* Zero s (size m) */
        vxorpd  %ymm0, %ymm0, %ymm0
        testq   %r15, %r15
        jz      .L_s_done
        movq    %r15, %rcx
        movq    %r12, %rdi
.L_s_zero_vec:
        cmpq    $4, %rcx
        jb      .L_s_zero_scalar
        vmovapd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rcx
        jmp     .L_s_zero_vec
.L_s_zero_scalar:
        testq   %rcx, %rcx
        jz      .L_s_done
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rcx
        jmp     .L_s_zero_scalar
.L_s_done:

        /* Accumulate s += r[i] * A[i,:] for each row i */
        testq   %r14, %r14
        jz      .L_all_done
        movq    %r14, %rcx        /* rcx = n */
        movq    %r13, %rsi        /* rsi = A row 0 */
        movq    %r11, %rdi        /* rdi = r */
        movq    %r12, %r8         /* r8 = s (base) */
        movq    %r15, %r9         /* r9 = m */
.L_s_row_loop:
        /* Load r[i] and broadcast */
        vmovsd  (%rdi), %xmm1
        vbroadcastsd %xmm1, %ymm1
        /* s[0..m-1] += r[i] * A[i, 0..m-1] */
        testq   %r9, %r9
        jz      .L_s_next_row
        movq    %r9, %r10         /* r10 = m */
        movq    %rsi, %r11        /* r11 = A row */
        movq    %r8, %rdx         /* rdx = s */
.L_s_accum_vec:
        cmpq    $4, %r10
        jb      .L_s_accum_scalar
        vmovapd (%rdx), %ymm2     /* load s */
        vmovapd (%r11), %ymm3     /* load A row */
        vfmadd231pd %ymm1, %ymm3, %ymm2  /* ymm2 = ymm1*ymm3 + ymm2 */
        vmovapd %ymm2, (%rdx)     /* store s */
        addq    $32, %r11
        addq    $32, %rdx
        subq    $4, %r10
        jmp     .L_s_accum_vec
.L_s_accum_scalar:
        testq   %r10, %r10
        jz      .L_s_next_row
        vmovsd  (%rdx), %xmm2
        vmovsd  (%r11), %xmm3
        vfmadd231sd %xmm1, %xmm3, %xmm2
        vmovsd  %xmm2, (%rdx)
        addq    $8, %r11
        addq    $8, %rdx
        decq    %r10
        jmp     .L_s_accum_scalar
.L_s_next_row:
        addq    $8, %rdi          /* r++ */
        addq    %r15, %rsi        /* A += m (next row) */
        decq    %rcx
        jnz     .L_s_row_loop

.L_all_done:
        /* ---- epilogue ---- */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

.size   bicg, .-bicg
.section .note.GNU-stack,"",@progbits
