/*
 * bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
 *
 * System V ABI args:
 *   rdi = m
 *   rsi = n
 *   rdx = A   (n*m doubles, row-major)
 *   rcx = s   (m doubles)
 *   r8  = q   (n doubles)
 *   r9  = p   (m doubles)
 *   8(%rsp) at entry = r (n doubles)
 *
 * After prologue (6 pushes = 48 bytes, plus subq $32), r is at 8-(-80) = 88(%rsp).
 */

.globl bicg
.type  bicg, @function
.text
bicg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    subq    $32, %rsp               /* scratch + alignment */

    /* Save args in callee-saved regs */
    movq    %rdi, %r12              /* r12 = m */
    movq    %rsi, %r13              /* r13 = n */
    movq    %rdx, %r14              /* r14 = A */
    movq    %rcx, %rbx              /* rbx = s */
    movq    %r8,  %rbp              /* rbp = q */
    /* r9 = p (kept throughout) */

    /* Save r pointer at 0(%rsp) */
    movq    88(%rsp), %rax
    movq    %rax, 0(%rsp)

    /* ------------------------------------------------------------------ *
     * Zero out s[0..m-1]
     * ------------------------------------------------------------------ */
    xorq    %rax, %rax              /* pos = 0 */
    movq    %r12, %rdx
    shrq    $2, %rdx                /* kw = m / 4 */
    testq   %rdx, %rdx
    jz      .zero_s_scalar
    vxorpd  %ymm0, %ymm0, %ymm0
.zero_s_vec:
    vmovupd %ymm0, (%rbx,%rax,8)
    addq    $4, %rax
    decq    %rdx
    jnz     .zero_s_vec

.zero_s_scalar:
    cmpq    %r12, %rax
    jge     .after_zero_s
    vxorpd  %xmm0, %xmm0, %xmm0
.zero_s_scalar_loop:
    vmovsd  %xmm0, (%rbx,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    jl      .zero_s_scalar_loop

.after_zero_s:
    /* ------------------------------------------------------------------ *
     * Main loop over rows i = 0 .. n-1
     * ------------------------------------------------------------------ */
    xorq    %r15, %r15              /* i = 0 */
    cmpq    %r13, %r15
    jge     .done

.row_loop:
    /* row_ptr = A + (i*m)*8  (use rdx for row_ptr; keep it changed only here) */
    movq    %r15, %rdx
    imulq   %r12, %rdx              /* rdx = i*m */
    leaq    (%r14,%rdx,8), %rdx     /* rdx = &A[i*m] */

    /* Broadcast r[i] to all 4 lanes of ymm1 (also populates xmm1 low lane) */
    movq    0(%rsp), %rax
    vbroadcastsd (%rax,%r15,8), %ymm1

    /* q[i] accumulator (initially 0). Keep in xmm12 so tail can run scalar adds. */
    vxorpd  %ymm12, %ymm12, %ymm12

    /* j index and remaining count */
    xorq    %rsi, %rsi              /* j = 0 */
    movq    %r12, %rax
    subq    %rsi, %rax              /* rax = m - j */
    cmpq    $4, %rax
    jl      .j_scalar_loop

.j_vec_loop:
    /* Load 4 doubles */
    vmovupd (%rdx,%rsi,8), %ymm0    /* A row  */
    vmovupd (%rbx,%rsi,8), %ymm3    /* s[j..] */
    vmovupd (%r9,%rsi,8),  %ymm4    /* p[j..] */

    /* s[j..] += r_i * A[i,j..] */
    vmulpd  %ymm1, %ymm0, %ymm5
    vaddpd  %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%rbx,%rsi,8)

    /* q[i] += A[i,j..] * p[j..] */
    vmulpd  %ymm0, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm12, %ymm12

    addq    $4, %rsi
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .j_vec_loop

    /* Reduce ymm12 -> xmm12[0] (= X0 + X1 + X2 + X3) */
    vextractf128 $1, %ymm12, %xmm13
    vaddpd  %xmm13, %xmm12, %xmm12   /* xmm12 = [X0+X2, X1+X3] */
    vhaddpd %xmm12, %xmm12, %xmm12   /* xmm12[0] = (X0+X2) + (X1+X3) */

.j_scalar_loop:
    /* rdx still holds row_ptr; rsi holds j */
    cmpq    %r12, %rsi
    jge     .row_end

    vmovsd  (%rdx,%rsi,8), %xmm0     /* A[i,j] */
    vmovsd  (%rbx,%rsi,8), %xmm3     /* s[j]   */
    vmovsd  (%r9,%rsi,8),  %xmm4     /* p[j]   */

    /* s[j] += r_i * A[i,j] */
    vmulsd  %xmm1, %xmm0, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5
    vmovsd  %xmm5, (%rbx,%rsi,8)

    /* q[i] += A[i,j] * p[j] */
    vmulsd  %xmm0, %xmm4, %xmm6
    vaddsd  %xmm6, %xmm12, %xmm12

    incq    %rsi
    jmp     .j_scalar_loop

.row_end:
    vmovsd  %xmm12, (%rbp,%r15,8)

    incq    %r15
    cmpq    %r13, %r15
    jl      .row_loop

.done:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
.size bicg, .-bicg
