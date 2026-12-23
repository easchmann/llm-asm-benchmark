/*
 * BICG kernel – x86-64 implementation (AVX2)
 *
 * void bicg(long m, long n,
 *           const double *A,   // row-major, n rows, m columns
 *           double *s,         // length m, output
 *           double *q,         // length n, output
 *           const double *p,   // length m, input
 *           const double *r)   // length n, input
 *
 * Calling convention: System V AMD64 ABI
 *   RDI = m, RSI = n, RDX = A, RCX = s, R8 = q, R9 = p
 *   [RSP+8] = r
 */

.text
.align 16
.globl  bicg
.type   bicg,@function

bicg:
    /* ------------------------------------------------------------
     * Prologue – save callee-saved registers and load arguments
     * ------------------------------------------------------------ */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12            /* r12 = m */
    movq    %rsi, %r13            /* r13 = n */
    movq    %rdx, %r14            /* r14 = A */
    movq    %rcx, %r15            /* r15 = s */
    movq    %r8,  %rbx            /* rbx = q */
    movq    %r9,  %rbp            /* rbp = p */
    movq    56(%rsp), %rsi        /* rsi = r  (6*8(saved regs) + 8(return addr) = 56) */

    /* ------------------------------------------------------------
     * Zero s[0..m-1]
     * ------------------------------------------------------------ */
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r12, %rcx            /* rcx = m */
    movq    %r15, %rdi            /* rdi = s */

zero_s_vec:
    cmpq    $4, %rcx
    jb      zero_s_scalar
    vmovapd %ymm0, (%rdi)
    addq    $32, %rdi
    subq    $4, %rcx
    jmp     zero_s_vec

zero_s_scalar:
    testq   %rcx, %rcx
    jz      s_zeroed
    vmovq   %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jmp     zero_s_scalar

s_zeroed:
    /* ------------------------------------------------------------
     * Main loop over rows i = 0 .. n-1
     * ------------------------------------------------------------ */
    xorq    %rax, %rax            /* rax = row index i */
    vxorpd  %ymm6, %ymm6, %ymm6   /* accumulator for q[i] */

row_loop:
    cmpq    %r13, %rax
    jae     all_done

    /* ---- addresses for this row ---- */
    leaq    (%r14,%rax,8), %rdi           /* rdi = &A[i*lda]  (lda = m) */
    imulq   %r12, %rax, %rdx              /* rdx = i*m        */
    leaq    (%r14,%rdx), %rdi             /* rdi = &A[i*m]    */

    /* load r[i] once, broadcast to ymm5 */
    vmovsd  (%rsi,%rax,8), %xmm5
    vbroadcastsd %xmm5, %ymm5

    /* pointers */
    movq    %rbp, %r8             /* r8  = p */
    movq    %r15, %r9             /* r9  = s */
    xorq    %rdx, %rdx            /* rdx = column index j */
    vxorpd  %ymm1, %ymm1, %ymm1   /* sum vector for q[i] */
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4

    /* --------------------------------------------------------
     * Vectorised inner loop (4 x 4 unrolled)
     * ------------------------------------------------------ */
inner_vec:
    leaq    (%r12,%rdx), %rcx
    subq    $16, %rcx
    cmpq    %rdx, %rcx
    jb      inner_tail

    /* ---- iteration 0 ---- */
    vmovapd (%rdi,%rdx,8), %ymm0          /* A[i][j..j+3]   */
    vmovapd (%r8,%rdx,8),  %ymm7          /* p[j..j+3]      */
    vfmadd231pd %ymm7, %ymm0, %ymm1       /* sum_q += A*p   */
    vmulpd  %ymm5, %ymm0, %ymm0           /* A * r[i]       */
    vaddpd  (%r9,%rdx,8), %ymm0, %ymm0    /* + s[j..j+3]    */
    vmovapd %ymm0, (%r9,%rdx,8)           /* store s        */

    /* ---- iteration 1 ---- */
    vmovapd 32(%rdi,%rdx,8), %ymm0
    vmovapd 32(%r8,%rdx,8),  %ymm7
    vfmadd231pd %ymm7, %ymm0, %ymm2
    vmulpd  %ymm5, %ymm0, %ymm0
    vaddpd  32(%r9,%rdx,8), %ymm0, %ymm0
    vmovapd %ymm0, 32(%r9,%rdx,8)

    /* ---- iteration 2 ---- */
    vmovapd 64(%rdi,%rdx,8), %ymm0
    vmovapd 64(%r8,%rdx,8),  %ymm7
    vfmadd231pd %ymm7, %ymm0, %ymm3
    vmulpd  %ymm5, %ymm0, %ymm0
    vaddpd  64(%r9,%rdx,8), %ymm0, %ymm0
    vmovapd %ymm0, 64(%r9,%rdx,8)

    /* ---- iteration 3 ---- */
    vmovapd 96(%rdi,%rdx,8), %ymm0
    vmovapd 96(%r8,%rdx,8),  %ymm7
    vfmadd231pd %ymm7, %ymm0, %ymm4
    vmulpd  %ymm5, %ymm0, %ymm0
    vaddpd  96(%r9,%rdx,8), %ymm0, %ymm0
    vmovapd %ymm0, 96(%r9,%rdx,8)

    addq    $16, %rdx
    jmp     inner_vec

inner_tail:
    /* --------------------------------------------------------
     * Remainder loop (scalar)
     * ------------------------------------------------------ */
    cmpq    %r12, %rdx
    jae     row_end

scalar_loop:
    vmovsd  (%rdi,%rdx,8), %xmm0          /* Aij */
    vmovsd  (%r8,%rdx,8),  %xmm7          /* p[j] */
    vfmadd231sd %xmm7, %xmm0, %xmm1       /* sum_q (low lane of ymm1) */
    vmulsd  %xmm5, %xmm0, %xmm0           /* Aij * r[i] */
    vaddsd  (%r9,%rdx,8), %xmm0, %xmm0    /* + s[j] */
    vmovsd  %xmm0, (%r9,%rdx,8)           /* store s[j] */
    incq    %rdx
    cmpq    %r12, %rdx
    jb      scalar_loop

row_end:
    /* horizontal add of ymm1..ymm4 -> q[i] */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vmovsd  %xmm1, (%rbx,%rax,8)          /* q[i] = sum */

    incq    %rax
    jmp     row_loop

all_done:
    /* ------------------------------------------------------------
     * Epilogue
     * ------------------------------------------------------------ */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size bicg, .-bicg
