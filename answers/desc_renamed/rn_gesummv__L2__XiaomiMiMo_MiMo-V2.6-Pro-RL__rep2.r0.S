/*
 * combo_matvec.S
 *
 * void combo_matvec(double *out, const double *Q, double b2, long n,
 *                   double *work, const double *P, double a1, const double *xv);
 *
 * Computes:  out = a1 * (P * xv) + b2 * (Q * xv)
 *
 * P and Q are n x n stored column-major (element (i,j) at index j*n + i).
 * out, work, xv are vectors of length n (n >= 1).  work is scratch only.
 *
 * System V AMD64 calling convention:
 *   rdi = out   rsi = Q   xmm0 = b2   rdx = n
 *   rcx = work  r8 = P    xmm1 = a1   r9  = xv
 *
 * Only SSE2/AVX instructions are used.
 */

        .text

/* ---------------------------------------------------------------------
 * ACC_COL : dst[i] += scale * src[i],  i = 0 .. count-1
 *   rdi = destination pointer   (advanced)
 *   rsi = source pointer        (advanced)
 *   rcx = element count         (advanced)
 *   ymm0  = scale broadcast over 4 doubles (low 64 bits used in tail)
 * Clobbers ymm2, ymm3.
 * ------------------------------------------------------------------- */
        .macro  ACC_COL
        cmpq    $4, %rcx
        jl      1f
0:
        vmulpd  (%rsi), %ymm0, %ymm2          /* ymm2 = scale * src[i:i+3] */
        vaddpd  (%rdi), %ymm2, %ymm3          /* ymm3 = dst[i:i+3] + ymm2  */
        vmovupd %ymm3, (%rdi)
        addq    $32, %rdi
        addq    $32, %rsi
        subq    $4, %rcx
        cmpq    $4, %rcx
        jge     0b
1:
        testq   %rcx, %rcx
        jz      3f
2:
        vmulsd  (%rsi), %xmm0, %xmm2
        vaddsd  (%rdi), %xmm2, %xmm3
        vmovsd  %xmm3, (%rdi)
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rcx
        jnz     2b
3:
        .endm

/* ---------------------------------------------------------------------
 * ZERO_N : store 0.0 into count elements starting at rdi
 *   rdi = destination pointer (advanced), rcx = count (advanced)
 *   ymm0/xmm0 must be zero.
 * ------------------------------------------------------------------- */
        .macro  ZERO_N
        cmpq    $4, %rcx
        jl      1f
0:
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rcx
        cmpq    $4, %rcx
        jge     0b
1:
        testq   %rcx, %rcx
        jz      3f
2:
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rcx
        jnz     2b
3:
        .endm

        .p2align 4
        .globl  combo_matvec
        .type   combo_matvec, @function
combo_matvec:
        .cfi_startproc
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp

        /* register allocation -------------------------------------------- */
        movq    %rsi, %r10                  /* r10 = Q                      */
        movq    %rdx, %r12                  /* r12 = n                      */
        movq    %rcx, %r13                  /* r13 = work                   */
        movq    %rdi, %r14                  /* r14 = out                    */
        movq    %r9,  %r15                  /* r15 = xv                     */
        /* r8  = P (advancing column pointer)                            */

        /* park the two scalars in memory and broadcast them ------------- */
        vmovsd  %xmm1, (%rsp)               /* a1                           */
        vmovsd  %xmm0, 8(%rsp)              /* b2                           */
        vbroadcastsd (%rsp),  %ymm15        /* ymm15 = a1                   */
        vbroadcastsd 8(%rsp), %ymm14        /* ymm14 = b2                   */

        /* zero the output vectors work[] and out[] ---------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r13, %rdi
        movq    %r12, %rcx
        ZERO_N
        movq    %r14, %rdi
        movq    %r12, %rcx
        ZERO_N

        /* --------------------------------------------------------------
         * work = P * xv    (accumulate column by column)
         * -------------------------------------------------------------- */
        xorq    %rbx, %rbx                  /* rbx = column index j        */
.Lp_col:
        cmpq    %r12, %rbx
        jge     .Lp_end
        vbroadcastsd (%r15,%rbx,8), %ymm0   /* scale = xv[j]               */
        movq    %r13, %rdi                  /* dst = work                  */
        movq    %r8,  %rsi                  /* src = P column j            */
        movq    %r12, %rcx                  /* count = n                   */
        ACC_COL
        leaq    (%r8,%r12,8), %r8           /* P pointer -> next column    */
        incq    %rbx
        jmp     .Lp_col
.Lp_end:

        /* --------------------------------------------------------------
         * out = Q * xv     (accumulate column by column)
         * -------------------------------------------------------------- */
        xorq    %rbx, %rbx
.Lq_col:
        cmpq    %r12, %rbx
        jge     .Lq_end
        vbroadcastsd (%r15,%rbx,8), %ymm0   /* scale = xv[j]               */
        movq    %r14, %rdi                  /* dst = out                   */
        movq    %r10, %rsi                  /* src = Q column j            */
        movq    %r12, %rcx                  /* count = n                   */
        ACC_COL
        leaq    (%r10,%r12,8), %r10         /* Q pointer -> next column    */
        incq    %rbx
        jmp     .Lq_col
.Lq_end:

        /* --------------------------------------------------------------
         * out[i] = a1 * work[i] + b2 * out[i]
         * -------------------------------------------------------------- */
        movq    %r14, %rdi
        movq    %r13, %rsi
        movq    %r12, %rcx
        cmpq    $4, %rcx
        jl      .Lc_tail
.Lc_vec:
        vmulpd  (%rsi), %ymm15, %ymm2       /* a1 * work[i:i+3]            */
        vmulpd  (%rdi), %ymm14, %ymm3       /* b2 * out [i:i+3]            */
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%rdi)
        addq    $32, %rdi
        addq    $32, %rsi
        subq    $4, %rcx
        cmpq    $4, %rcx
        jge     .Lc_vec
.Lc_tail:
        testq   %rcx, %rcx
        jz      .Ldone
.Lc_scalar:
        vmulsd  (%rsi), %xmm15, %xmm2
        vmulsd  (%rdi), %xmm14, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdi)
        addq    $8, %rdi
        addq    $8, %rsi
        decq    %rcx
        jnz     .Lc_scalar
.Ldone:
        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .cfi_endproc
        .size   combo_matvec, .-combo_matvec

        .section .note.GNU-stack,"",@progbits
