/* gemver implementation */
/* System V AMD64 ABI:
   rdi: n
   xmm0: alpha
   xmm1: beta
   rsi: A
   rdx: u1
   rcx: v1
   r8:  u2
   r9:  v2
   stack: w, x, y, z
*/

    .text
    .globl gemver
    .type gemver, @function
gemver:
    /* Standard Prologue */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Move scalar args to non-volatile registers to free up XMMs */
    movsd   %xmm0, %xmm15  /* xmm15 = alpha */
    movsd   %xmm1, %xmm14  /* xmm14 = beta */

    /* Register map:
       r15: n
       rsi: A (Matrix pointer, input/output)
       rdx: u1
       rcx: v1
       r8:  u2
       r9:  v2
       r10: w
       r11: x
       r12: y
       r13: z
    */

    /* Validate n >= 1 as per problem description, but handle gracefully */
    cmpq    $1, %rdi
    jl      .L_return

    /* Load stack arguments (passed in order: w, x, y, z) */
    movq    16(%rbp), %r10  /* w */
    movq    24(%rbp), %r11  /* x */
    movq    32(%rbp), %r12  /* y */
    movq    40(%rbp), %r13  /* z */
    movq    %rdi, %r15      /* r15 = n */

    /* Precompute n * 8 for row strides */
    movq    %r15, %r14
    shlq    $3, %r14        /* r14 = n * 8 bytes */

    /* =========================================
       Loop 1: Update A
       A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
       ========================================= */
    xorq    %rbx, %rbx      /* i = 0 */

.L_loop1_i:
    cmpq    %r15, %rbx
    jge     .L_loop1_end

    /* Calculate row offset: A_row = A + i * n * 8 */
    movq    %rbx, %rax
    imulq   %r14, %rax
    leaq    (%rsi, %rax), %r8  /* r8 points to A[i][0] */

    /* Scalars for row i */
    movsd   (%rdx, %rbx, 8), %xmm0  /* u1[i] */
    movsd   (%r8, %rbx, 8), %xmm0   /* u2[i] -- Reload u2[i], r8 used for A offset earlier? */
    /* Correction: r8 was overwritten for A offset. Reload u2 pointer? No, r8 was u2.
       Let's use rbx-indexed addressing for u2. */

    movsd   (%rdx, %rbx, 8), %xmm0  /* u1[i] */
    movsd   (%r9, %rbx, 8), %xmm2   /* u2[i] - wait, r9 is v2.
       Correct mapping:
       rdx = u1
       r8 = u2
       rcx = v1
       r9 = v2
       Fetch u2[i]: movsd (%r8, %rbx, 8), %xmm2
       Fetch v2[j]: movsd (%r9, %rax, 8), %xmm3
    */

    /* Let's rewrite the scalars fetch cleanly */
    movsd   (%rdx, %rbx, 8), %xmm0  /* u1[i] */
    movsd   (%r8, %rbx, 8), %xmm2   /* u2[i] */
    
    /* Vectorized Loop 1 */
    xorq    %rax, %rax      /* j = 0 */
    movq    %r15, %rcx
    andq    $-4, %rcx       /* Vectorized stop limit (floor to multiple of 4) */

.L_loop1_vec:
    cmpq    %rcx, %rax
    jge     .L_loop1_vec_end

    /* Load vectors */
    vmovupd (%rcx, %rax, 8), %ymm3  /* v1[j:j+3] - WAIT rcx used as limit now. 
       Stack corruption risk if I use rcx for v1 pointer? 
       v1 pointer is %rcx. I must not overwrite %rcx with loop limit.
       Use %rax for j, and compute limit in a scratch register (e.g. %rbx is i).
       I can move limit to a register like %rbp or stack, or use a register saved earlier.
       Let's use %rsp or %rbp? %rbp is frame pointer.
       I'll move limit to %r15 temporarily? No, r15 is n.
       Let's use the stack for the vector bound or recalculate.
       Actually, we can reuse %r10 until Loop 3, but r10 is w.
       Let's move looping limit to %r15 temporarily? No, n is needed.
       
       Solution: Use shadow register %rax for j.
       Loop bound: %rcx is v1.
       Let's save v1 pointer to %rbp (Frame pointer is not strictly needed after prologue? No, stack args need +16(%rbp)).
       Let's push v1, v2, u1, u2 to stack space or just accept register juggling.
       
       Actually, I can use %rax for j. I just need a limit register.
       I have 0 free GPRs.
       r15 (n), rsi (A), rdx (u1), rcx (v1), r8 (u2), r9 (v2), r10 (w), r11 (x), r12 (y), r13 (z), rbx (i).
       
       I will use %rsp (we have stack space) or just rename.
       Actually, I can use `cmpq %r15, %rax` for the scalar tail and `cmpq %r15, %limit` for vector.
       I'll just push/limit to stack at -8(%rbp) or just recompute `movq %r15, %rbp` ... no.
       Let's just use `movq %rdx, %rbp` (Temporarily move u1 to rbp) for v1 limit?
       No, I need the register for limit.
       Let's rely on the fact that I can re-derive v1 from stack? No, v1 not on stack.
       
       I will allocate stack locals in prologue.
       Add `subq $16, %rsp`.
    */
    
    /* --- RESTARTING ASSEMBLY LOGIC WITH STACK LOCALS FOR REG PRESSURE --- */

    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save FP and stack args */
    subq    $8, %rsp        /* Alignment */
    
    /* Register map:
       rdi = n
       xmm0 = alpha, xmm1 = beta
       rsi = A
       rdx = u1
       rcx = v1
       r8  = u2
       r9  = v2
       stack(16+) = w, x, y, z
    */
    movsd   %xmm0, %xmm15  /* alpha */
    movsd   %xmm1, %xmm14  /* beta */

    cmpq    $1, %rdi
    jl      .L_epilogue

    movq    %rdi, %r15      /* r15 = n */

    /* Load stack args */
    movq    16(%rbp), %r10  /* w */
    movq    24(%rbp), %r11  /* x */
    movq    32(%rbp), %r12  /* y */
    movq    40(%rbp), %r13  /* z */

    /* strides */
    movq    %r15, %r14
    shlq    $3, %r14        /* r14 = n*8 */

    /* Loop 1: Update A */
    xorq    %rbx, %rbx      /* i = 0 */

.L_L1_I:
    cmpq    %r15, %rbx
    jge     .L_L1_End

    /* Row pointers */
    movq    %rbx, %rax
    imulq   %r14, %rax
    leaq    (%rsi, %rax), %rbp /* rbp = A[i][0] */

    /* Scalars u1[i], u2[i] */
    movsd   (%rdx, %rbx, 8), %xmm0  /* u1[i] */
    movsd   (%r8, %rbx, 8), %xmm2   /* u2[i] */

    /* Vector Bound */
    movq    %r15, %r15      /* n */
    /* Use stack for vector limit to free %rcx (v1) */
    /* We added 8 bytes of padding. Use -24(%rbp) ? No, -8(%rbp) is safe given 5 pushes (40) + 8 (sub) = 48 aligned. */
    
    /* Vec Loop */
    xorq    %rax, %rax      /* j = 0 */
    movq    %r15, %r12      /* Vec Limit (save n in r12 temporarily, y is not used in loop 1) */
    
.L_L1_Vec:
    cmpq    %r12, %rax
    jge     .L_L1_Sca

    /* v1[j:j+3] -> %ymm3 */
    vmovupd (%rcx, %rax, 8), %ymm3
    
    /* u1[i] * v1 -> ymm3 */
    vmulpd  %ymm3, %ymm0, %ymm3    /* Broadcast u1[i] works with Register-Operand form? Yes, broadcasts scalar to all lanes in AVX vector-scalar op. */

    /* v2[j:j+3] -> %ymm4 */
    vmovupd (%r9, %rax, 8), %ymm4
    
    /* u2[i] * v2 -> ymm4 */
    vmulpd  %ymm4, %ymm2, %ymm4

    /* Sum */
    vaddpd  %ymm4, %ymm3, %ymm3

    /* A[i][j:j+3] += sum */
    vaddpd  (%rbp, %rax, 8), %ymm3, %ymm3
    vmovupd %ymm3, (%rbp, %rax, 8)

    addq    $4, %rax
    jmp     .L_L1_Vec

.L_L1_Sca:
    /* Scalar Tail */
    cmpq    %r15, %rax
    jge     .L_L1_Next
    
    movsd   (%rcx, %rax, 8), %xmm3  /* v1[j] */
    mulsd   %xmm0, %xmm3            /* * u1[i] */
    movsd   (%r9, %rax, 8), %xmm4   /* v2[j] */
    mulsd   %xmm2, %xmm4            /* * u2[i] */
    addsd   %xmm4, %xmm3            /* sum */
    addsd   (%rbp, %rax, 8), %xmm3  /* + A[i][j] */
    movsd   %xmm3, (%rbp, %rax, 8)
    
    incq    %rax
    jmp     .L_L1_Sca

.L_L1_Next:
    incq    %rbx
    /* Restore r12 (y) before next iteration? Not needed in loop 1, but we used it. 
       It's best to restore r12 from stack if needed? 
       Wait, r12 holds `y`. We smashed it with Vec Limit!
       Let's use `r15` for Vec Limit? `r15` is `n`. 
       I used `r12` to hold limit. `r12` was `y`. 
       `y` is not used in Loop 1.
       In Loop 2, `y` is needed.
       I MUST restore `y` to `r12` before Loop 2 starts.
       `y` is at 32(%rbp).
    */
    jmp     .L_L1_I

.L_L1_End:
    /* Restore r12 (y) that might have been smashed */
    movq    32(%rbp), %r12  /* y */
    movq    %r15, %r15      /* Ensure n is intact (it was) */

    /* =========================================
       Loop 2: x += beta * A.T * y
       x[i] = x[i] + beta * sum(A[j][i] * y[j])
       ========================================= */
    
    /* This is dot product for each column i */
    xorq    %rbx, %rbx      /* i = 0 */

.L_L2_I:
    cmpq    %r15, %rbx
    jge     .L_L2_End

    /* Load x[i] into accumulator xmm5 */
    movsd   (%r11, %rbx, 8), %xmm5

    /* Vectorized Dot Product Setup */
    xorq    %rax, %rax      /* j = 0 */
    
    /* Vector loop */
    movq    %r15, %r13      /* Vec Limit. Smash r13 (z) temporarily? 
                               Yes, z not used in Loop 2. Restore later. */
    vpxor   %ymm0, %ymm0, %ymm0 /* acc0 */
    
    /* Check alignment/simple loop */
    /* Bound for vector loop */
    movq    %r15, %r14      /* Wait, r14 is stride. Don't smash. */
    /* Use %rcx? %rcx is v1. Not used in Loop 2. */
    movq    %r15, %rcx      /* Limit */
    andq    $-4, %rcx

.L_L2_Vec:
    cmpq    %rcx, %rax
    jge     .L_L2_Sca_Req

    /* Load A[j][i]. Column stride is n*8.
       Pseudo: ptr = A + j*stride + i*8
    */
    /* Compute A offset for column i */
    /* Base: rsi + rbx*8 */
    
    /* Loop body */
    vmovapd %ymm0, %ymm1    /* Save acc? FMA is better. */
    
    /* Load 4 not contiguous A elements? NO. A[j][i] are separated by n.
       This requires gather or scalar loads.
       AVX2 has `vgatherqpd`.
       If we use gather, we can vectorize.
       
       However, gather is complex and slow on some uarch.
       But it satisfies "AVX2 allowed".
       Or we stick to Scalar Loop 2. It is O(n^2) reads.
       
       Let's try to optimize using FMA (Fused Multiply Add) in scalar loop.
       x[i] += A[j][i] * y[j] * beta
       
       Vectorizing a transpose-multiply without gather is hard.
       Let's perform Scalar Loop with FMA for speed and correctness.
    */

.L_L2_Sca:
    cmpq    %r15, %rax
    jge     .L_L2_Latch

    /* Compute address of A[j][i] */
    /* offset = j * n + i */
    movq    %rax, %rbp
    imulq   %r15, %rbp      /* j * n */
    addq    %rbx, %rbp      /* + i */
    
    movsd   (%rsi, %rbp, 8), %xmm1 /* A[j][i] */
    movsd   (%r12, %rax, 8), %xmm2 /* y[j] */
    
    /* FMA: xmm5 += xmm1 * xmm2 */
    vfmadd231sd %xmm1, %xmm2, %xmm5

    incq    %rax
    jmp     .L_L2_Sca

.L_L2_Latch:
    /* Multiply result by beta and store */
    mulsd   %xmm14, %xmm5   /* * beta */
    movsd   %xmm5, (%r11, %rbx, 8) /* x[i] */

    incq    %rbx
    jmp     .L_L2_I

.L_L2_End:
    /* Restore smashed registers */
    movq    32(%rbp), %r12  /* y */
    movq    40(%rbp), %r13  /* z */
    /* Also rcx was smashed with limit. Restore v1 if needed? 
       v1 (rcx) needed in Loop 1 only? Yes.
       u2 (r8) needed in Loop 1 only? Yes.
    */

    /* =========================================
       Loop 3: x += z
       ========================================= */
    xorq    %rbx, %rbx
.L_L3_I:
    cmpq    %r15, %rbx
    jge     .L_L3_End

    /* Vectorized */
    movq    %r15, %rcx
    andq    $-4, %rcx
    
.L_L3_Vec:
    cmpq    %rcx, %rbx
    jge     .L_L3_Sca

    vmovupd (%r11, %rbx, 8), %ymm0
    vaddpd  (%r13, %rbx, 8), %ymm0, %ymm0
    vmovupd %ymm0, (%r11, %rbx, 8)

    addq    $4, %rbx
    jmp     .L_L3_Vec

.L_L3_Sca:
    cmpq    %r15, %rbx
    jge     .L_L3_End

    movsd   (%r11, %rbx, 8), %xmm0
    addsd   (%r13, %rbx, 8), %xmm0
    movsd   %xmm0, (%r11, %rbx, 8)

    incq    %rbx
    jmp     .L_L3_Sca

.L_L3_End:

    /* =========================================
       Loop 4: w += alpha * A * x
       w[i] = w[i] + alpha * sum(A[i][j] * x[j])
       ========================================= */
    
    xorq    %rbx, %rbx      /* i = 0 */

.L_L4_I:
    cmpq    %r15, %rbx
    jge     .L_L4_End

    /* Row i = A[i][0] */
    movq    %rbx, %rax
    imulq   %r15, %rax      /* i * n */
    leaq    (%rsi, %rax, 8), %rbp /* Use rbp? Smash frame? 
                                     Avoid. Calc addr inside loop. */
    
    /* Acc for sum */
    vpxor   %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax  /* j = 0 */

    /* Vector Limit */
    movq    %r15, %rcx
    andq    $-4, %rcx

.L_L4_Vec:
    cmpq    %rcx, %rax
    jge     .L_L4_Scalar

    /* Load A[i][j:j+3] */
    vmovupd (%rsi, %rax, 8), %ymm1 /* Wait. A[i][j] is contiguous in j? Yes.
                                    Base: rsi + i*n*8.
                                    Need to compute Base. */
    /* Fix Base calc */
    /* Use %r14 (stride) and %rbx (i). Base = %rsi + %rbx * %r14 */
    /* r14 is n*8. */
    
    /* load A[i][j..] */
    /* We need Base register. Can use %rdx? u1 not used in Loop 4. */
    movq    %rbx, %rdx
    imulq   %r14, %rdx
    addq    %rsi, %rdx      /* rdx = &A[i][0] */
    
    /* load x[j..] */
    vmovupd (%r12, %rax, 8), %ymm2 /* Wait r12 is y. x is r11. */
    vmovupd (%r11, %rax, 8), %ymm2

    /* load A[i][j..] */
    vmovupd (%rdx, %rax, 8), %ymm1

    /* FMA3: acc += A * x */
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $4, %rax
    jmp     .L_L4_Vec

.L_L4_Scalar:
    cmpq    %r15, %rax
    jge     .L_L4_Latch

    movsd   (%r12, %rax, 8), %xmm2 /* r12 is y? No. x is r11. */
    movsd   (%r11, %rax, 8), %xmm2
    movsd   (%rdx, %rax, 8), %xmm1

    vfmadd231sd %xmm1, %xmm2, %xmm0

    incq    %rax
    jmp     .L_L4_Scalar

.L_L4_Latch:
    /* Horizontal add xmm0 */
    /* Using AVX */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    /* Summation of 2 doubles in xmm0 */
    vhaddpd %xmm0, %xmm0, %xmm0   /* Adds lane 0+1 */
    
    /* * alpha */
    mulsd   %xmm15, %xmm0

    /* w[i] += ... */
    addsd   (%r10, %rbx, 8), %xmm0
    movsd   %xmm0, (%r10, %rbx, 8)

    incq    %rbx
    jmp     .L_L4_I

.L_L4_End:
    vzeroupper

.L_epilogue:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

