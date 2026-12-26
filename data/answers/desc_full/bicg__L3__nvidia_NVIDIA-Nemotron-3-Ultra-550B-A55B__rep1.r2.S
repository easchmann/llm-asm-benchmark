.text
.globl bicg
.type bicg, @function
bicg:
    /* Load 7th argument (r) from stack before pushing callee-saved regs */
    movq    8(%rsp), %r10           /* r */

    /* Save callee-saved registers we will use */
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Register assignment:
       %rdi = m, %rsi = n, %rdx = A (will save to %r15), %rcx = s,
       %r8  = q, %r9  = p, %r10 = r
       %r11 = m4 (largest multiple of 4 <= m)
       %r12 = row_ptr (current row of A)
       %r13 = m8 (m*8)
       %r14 = i (outer loop index)
       %r15 = A_base
       %rax = j (inner loop index) */

    movq    %rdx, %r15              /* save A base */
    movq    %rdi, %r11
    andq    $-4, %r11               /* m4 = m & -4 */
    movq    %rdi, %r13
    shlq    $3, %r13                /* m8 = m * 8 */
    movq    %r15, %r12              /* row_ptr = A */

    /* ================================================================
       Part 1: s = A^T * r
       Zero s (size m)
    ================================================================ */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax              /* j = 0 */
zero_s_vec:
    cmpq    %rax, %r11
    jge     zero_s_scalar
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     zero_s_vec
zero_s_scalar:
    cmpq    %rax, %rdi
    jge     zero_s_done
    movq    $0, (%rcx,%rax,8)
    incq    %rax
    jmp     zero_s_scalar
zero_s_done:

    /* Main loop over rows i */
    xorq    %r14, %r14              /* i = 0 */
outer1:
    cmpq    %r14, %rsi
    jge     outer1_done

    /* Broadcast r[i] */
    vmovsd  (%r10,%r14,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Inner loop over columns j (vectorized) */
    xorq    %rax, %rax              /* j = 0 */
inner1_vec:
    cmpq    %rax, %r11
    jge     inner1_scalar
    vmovupd (%r12,%rax,8), %ymm0    /* load 4 elements of A[i, j:j+3] */
    vmulpd  %ymm1, %ymm0, %ymm0     /* multiply by r[i] */
    vaddpd  (%rcx,%rax,8), %ymm0, %ymm0  /* add to s[j:j+3] */
    vmovupd %ymm0, (%rcx,%rax,8)    /* store back */
    addq    $4, %rax
    jmp     inner1_vec

inner1_scalar:
    cmpq    %rax, %rdi
    jge     inner1_done
    vmovsd  (%r12,%rax,8), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  (%rcx,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     inner1_scalar
inner1_done:

    /* Next row */
    addq    %r13, %r12              /* row_ptr += m*8 */
    incq    %r14
    jmp     outer1
outer1_done:

    /* ================================================================
       Part 2: q = A * p
       Zero q (size n)
    ================================================================ */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rsi, %rdx
    andq    $-4, %rdx               /* n4 = n & -4 */
    xorq    %rax, %rax              /* i = 0 */
zero_q_vec:
    cmpq    %rax, %rdx
    jge     zero_q_scalar
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     zero_q_vec
zero_q_scalar:
    cmpq    %rax, %rsi
    jge     zero_q_done
    movq    $0, (%r8,%rax,8)
    incq    %rax
    jmp     zero_q_scalar
zero_q_done:

    /* Main loop over rows i */
    movq    %r15, %r12              /* row_ptr = A */
    xorq    %r14, %r14              /* i = 0 */
outer2:
    cmpq    %r14, %rsi
    jge     outer2_done

    /* Accumulators for 4 lanes: xmm5 (lanes 0,1), xmm6 (lanes 2,3) */
    vxorpd  %xmm5, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6

    /* Inner loop over columns j (vectorized) */
    xorq    %rax, %rax              /* j = 0 */
inner2_vec:
    cmpq    %rax, %r11
    jge     inner2_scalar
    vmovupd (%r9,%rax,8), %ymm0     /* load 4 elements of p */
    vmovupd (%r12,%rax,8), %ymm1    /* load 4 elements of A[i, j:j+3] */
    vmulpd  %ymm0, %ymm1, %ymm0
    vextractf128 $0, %ymm0, %xmm0   /* lanes 0,1 */
    vextractf128 $1, %ymm0, %xmm1   /* lanes 2,3 */
    vaddpd  %xmm0, %xmm5, %xmm5
    vaddpd  %xmm1, %xmm6, %xmm6
    addq    $4, %rax
    jmp     inner2_vec

inner2_scalar:
    cmpq    %rax, %rdi
    jge     inner2_done
    /* Scalar remainder: accumulate into correct lane */
    vmovsd  (%r9,%rax,8), %xmm7
    vmovsd  (%r12,%rax,8), %xmm8
    vmulsd  %xmm7, %xmm8, %xmm7     /* product in xmm7 (low 64 bits) */
    /* Determine lane = j & 3 */
    movq    %rax, %rdx
    andq    $3, %rdx
    cmpq    $0, %rdx
    je      add_lane0
    cmpq    $1, %rdx
    je      add_lane1
    cmpq    $2, %rdx
    je      add_lane2
    /* lane 3 */
    vxorpd  %xmm8, %xmm8, %xmm8     /* zero high lane */
    vmovsd  %xmm8, %xmm7, %xmm8     /* merge: high from xmm8 (0), low from xmm7 -> xmm8 */
    vpermilpd $1, %xmm8, %xmm8      /* move to high lane, low becomes 0 */
    vaddpd  %xmm8, %xmm6, %xmm6
    jmp     add_done
add_lane0:
    vaddsd  %xmm7, %xmm5, %xmm5
    jmp     add_done
add_lane1:
    vxorpd  %xmm8, %xmm8, %xmm8
    vmovsd  %xmm8, %xmm7, %xmm8     /* merge: high from xmm8 (0), low from xmm7 -> xmm8 */
    vpermilpd $1, %xmm8, %xmm8
    vaddpd  %xmm8, %xmm5, %xmm5
    jmp     add_done
add_lane2:
    vaddsd  %xmm7, %xmm6, %xmm6
    jmp     add_done
add_done:
    incq    %rax
    jmp     inner2_scalar
inner2_done:

    /* Horizontal sum of 4 lanes */
    vinsertf128 $1, %xmm6, %ymm5, %ymm5   /* combine into ymm5 */
    vextractf128 $1, %ymm5, %xmm6
    vaddpd  %xmm6, %xmm5, %xmm5           /* xmm5 = [lane0+lane2, lane1+lane3] */
    vhaddpd %xmm5, %xmm5, %xmm5           /* xmm5 = [sum, sum] */
    vmovsd  %xmm5, (%r8,%r14,8)           /* store q[i] */

    /* Next row */
    addq    %r13, %r12              /* row_ptr += m*8 */
    incq    %r14
    jmp     outer2
outer2_done:

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    vzeroupper
    ret

.size bicg, .-bicg
