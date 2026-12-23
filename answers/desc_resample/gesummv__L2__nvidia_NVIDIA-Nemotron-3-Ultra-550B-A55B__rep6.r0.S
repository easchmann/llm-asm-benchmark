.globl gesummv
.type gesummv, @function
gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments:
     * RDI = n (long)
     * XMM0 = alpha (double)
     * XMM1 = beta (double)
     * RSI = A (const double*)
     * RDX = B (const double*)
     * RCX = tmp (double*)
     * R8  = x (const double*)
     * R9  = y (double*)
     */

    /* Save arguments to callee-saved registers */
    movq    %rdi, %r13        /* n */
    movq    %rsi, %r12        /* A */
    movq    %rdx, %r13        /* B */  /* Wait, r13 used for n. Use r14 for B? */
    /* Registers: RBX, RBP, R12, R13, R14, R15 are callee-saved.
     * R12=A, R13=n, R14=B, R15=tmp? No, tmp is RCX (volatile). x is R8 (volatile). y is R9 (volatile).
     * Let's map:
     * RBX = row_stride (n*8)
     * RBP = n_rounded (n & -4)
     * R12 = A base
     * R13 = n
     * R14 = B base
     * R15 = x base
     * tmp in RCX (volatile, but we can move to R10/R11 if needed, or keep in RCX)
     * y in R9 (volatile)
     * alpha in XMM0, beta in XMM1
     */

    movq    %rsi, %r12        /* A */
    movq    %rdx, %r14        /* B */
    movq    %r8,  %r15        /* x */
    /* tmp in RCX, y in R9, n in RDI */
    movq    %rdi, %r13        /* n */

    /* Compute row_stride = n * 8 */
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %rbx        /* RBX = row_stride */

    /* Compute n_rounded = n & -4 */
    movq    %r13, %rax
    andq    $-4, %rax
    movq    %rax, %rbp        /* RBP = n_rounded */

    /* Outer loop over rows i */
    xorq    %r10, %r10        /* i = 0 */
.L_loop_i:
    cmpq    %r10, %r13
    jge     .L_end_loop_i

    /* Compute row pointers: rowA = A + i*stride, rowB = B + i*stride */
    movq    %r10, %rax
    imulq   %rbx, %rax        /* rax = i * stride */
    leaq    (%r12,%rax), %r11 /* r11 = rowA */
    leaq    (%r14,%rax), %rax /* rax = rowB */

    /* Clear vector accumulators */
    vxorpd  %ymm2, %ymm2, %ymm2   /* accA */
    vxorpd  %ymm3, %ymm3, %ymm3   /* accB */
    /* Clear scalar accumulators */
    vxorpd  %xmm7, %xmm7, %xmm7   /* accA_scalar */
    vxorpd  %xmm8, %xmm8, %xmm8   /* accB_scalar */

    /* Vectorized inner loop (j = 0 to n_rounded-1, step 4) */
    xorq    %rcx, %rcx        /* j = 0 */
.L_loop_j_vec:
    cmpq    %rcx, %rbp
    jge     .L_end_loop_j_vec

    /* Load x[j:j+3] */
    vmovupd (%r15,%rcx,8), %ymm4
    /* Load A[i, j:j+3] */
    vmovupd (%r11,%rcx,8), %ymm5
    /* Load B[i, j:j+3] */
    vmovupd (%rax,%rcx,8), %ymm6

    /* accA += A * x */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    /* accB += B * x */
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3

    addq    $4, %rcx
    jmp     .L_loop_j_vec

.L_end_loop_j_vec:
    /* Scalar remainder loop (j = n_rounded to n-1) */
    movq    %rbp, %rcx        /* j = n_rounded */
.L_loop_j_scalar:
    cmpq    %rcx, %r13
    jge     .L_end_loop_j_scalar

    movsd   (%r15,%rcx,8), %xmm4    /* x[j] */
    movsd   (%r11,%rcx,8), %xmm5    /* A[i,j] */
    movsd   (%rax,%rcx,8), %xmm6    /* B[i,j] */

    mulsd   %xmm4, %xmm5            /* A*x */
    addsd   %xmm5, %xmm7            /* accA_scalar */

    mulsd   %xmm4, %xmm6            /* B*x */
    addsd   %xmm6, %xmm8            /* accB_scalar */

    incq    %rcx
    jmp     .L_loop_j_scalar

.L_end_loop_j_scalar:
    /* Horizontal sum of vector accumulators */
    /* accA (ymm2) */
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm2, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    addsd   %xmm7, %xmm5            /* dotA in xmm5 */

    /* accB (ymm3) */
    vextractf128 $1, %ymm3, %xmm6
    vaddpd  %xmm3, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6
    addsd   %xmm8, %xmm6            /* dotB in xmm6 */

    /* Store tmp[i] = dotA */
    movsd   %xmm5, (%rcx,%r10,8)    /* rcx is tmp (original arg), r10 is i */
    /* Wait, tmp was in RCX initially. We used RCX for j loop. Need to restore or save tmp. */
    /* tmp is 6th arg, in RCX on entry. We clobbered RCX. Must save it. */
    /* Let's fix register allocation: save tmp to R10? R10 used for i. Save tmp to stack or callee-saved. */
    /* We have R12, R13, R14, R15, RBX, RBP. R12=A, R13=n, R14=B, R15=x. RBX=stride, RBP=n_rounded. */
    /* No free callee-saved reg for tmp. Save tmp on stack or use R10 for tmp and R11 for i? */
    /* R10, R11 are volatile. Better: save tmp to stack in prologue. */

    /* Re-evaluating register allocation to fix tmp/y clobber. */
    /* We'll restart register mapping in the actual code block below. */

.L_placeholder:
    nop

.L_end_loop_i:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gesummv, .-gesummv
