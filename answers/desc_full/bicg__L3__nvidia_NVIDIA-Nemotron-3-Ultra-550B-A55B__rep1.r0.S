.text
.globl bicg
.type bicg, @function
bicg:
    /* Save callee-saved registers */
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load 7th argument (r) from stack */
    movq    8(%rsp), %r10       /* r */

    /* Arguments:
       %rdi = m, %rsi = n, %rdx = A, %rcx = s, %r8 = q, %r9 = p, %r10 = r */

    /* Compute m4 = m & -4 (largest multiple of 4 <= m) */
    movq    %rdi, %r15
    andq    $-4, %r15

    /* ================================================================
       Part 1: s = A^T * r
       Zero s
    ================================================================ */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rcx, %r12          /* s_ptr */
    xorq    %r13, %r13          /* j = 0 */
zero_s_loop:
    cmpq    %r13, %rdi
    jge     zero_s_done
    leaq    4(%r13), %rax
    cmpq    %rax, %rdi
    jg      zero_s_scalar
    vmovupd %ymm0, (%r12)
    addq    $32, %r12
    addq    $4, %r13
    jmp     zero_s_loop
zero_s_scalar:
    movq    $0, (%r12)
    addq    $8, %r12
    incq    %r13
    cmpq    %r13, %rdi
    jl      zero_s_scalar
zero_s_done:

    /* Main loop over rows i */
    movq    %rdx, %r11          /* row_ptr = A */
    xorq    %rax, %rax          /* i = 0 */
outer1:
    cmpq    %rax, %rsi
    jge     outer1_done

    /* Broadcast r[i] */
    vmovsd  (%r10,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Inner loop over columns j (vectorized) */
    movq    %r11, %r12          /* a_ptr */
    movq    %rcx, %r13          /* s_ptr */
    xorq    %r14, %r14          /* j = 0 */
inner1_vec:
    cmpq    %r14, %r15
    jge     inner1_vec_done
    vmovupd (%r12), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  (%r13), %ymm0, %ymm0
    vmovupd %ymm0, (%r13)
    addq    $32, %r12
    addq    $32, %r13
    addq    $4, %r14
    jmp     inner1_vec
inner1_vec_done:

    /* Scalar remainder for columns */
    cmpq    %r14, %rdi
    jge     inner1_done
inner1_scalar:
    vmovsd  (%r12), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  (%r13), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13)
    addq    $8, %r12
    addq    $8, %r13
    incq    %r14
    cmpq    %r14, %rdi
    jl      inner1_scalar
inner1_done:

    /* Next row */
    leaq    (%r11,%rdi,8), %r11 /* row_ptr += m*8 */
    incq    %rax
    jmp     outer1
outer1_done:

    /* ================================================================
       Part 2: q = A * p
       Zero q
    ================================================================ */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r8, %r12           /* q_ptr */
    xorq    %r13, %r13          /* i = 0 */
zero_q_loop:
    cmpq    %r13, %rsi
    jge     zero_q_done
    leaq    4(%r13), %rax
    cmpq    %rax, %rsi
    jg      zero_q_scalar
    vmovupd %ymm0, (%r12)
    addq    $32, %r12
    addq    $4, %r13
    jmp     zero_q_loop
zero_q_scalar:
    movq    $0, (%r12)
    addq    $8, %r12
    incq    %r13
    cmpq    %r13, %rsi
    jl      zero_q_scalar
zero_q_done:

    /* Main loop over rows i */
    movq    %rdx, %r11          /* row_ptr = A */
    xorq    %rax, %rax          /* i = 0 */
outer2:
    cmpq    %rax, %rsi
    jge     outer2_done

    /* Accumulators for 4 lanes (split into two xmm registers) */
    vxorpd  %xmm5, %xmm5, %xmm5 /* lanes 0,1 */
    vxorpd  %xmm6, %xmm6, %xmm6 /* lanes 2,3 */

    movq    %r9, %r12           /* p_ptr */
    movq    %r11, %r13          /* a_ptr */
    xorq    %r14, %r14          /* j = 0 */
inner2_vec:
    cmpq    %r14, %r15
    jge     inner2_vec_done
    vmovupd (%r12), %ymm0       /* load 4 p elements */
    vmovupd (%r13), %ymm1       /* load 4 A elements */
    vmulpd  %ymm0, %ymm1, %ymm0
    vextractf128 $0, %ymm0, %xmm0   /* lanes 0,1 */
    vextractf128 $1, %ymm0, %xmm1   /* lanes 2,3 */
    vaddpd  %xmm0, %xmm5, %xmm5
    vaddpd  %xmm1, %xmm6, %xmm6
    addq    $32, %r12
    addq    $32, %r13
    addq    $4, %r14
    jmp     inner2_vec
inner2_vec_done:

    /* Scalar remainder for columns */
    cmpq    %r14, %rdi
    jge     inner2_done

    movq    %rax, %r10          /* save i */
inner2_scalar:
    vmovsd  (%r12), %xmm0
    vmovsd  (%r13), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm0

    /* Determine lane = j & 3 */
    movq    %r14, %rax
    andq    $3, %rax
    cmpq    $0, %rax
    je      add_lane0
    cmpq    $1, %rax
    je      add_lane1
    cmpq    $2, %rax
    je      add_lane2
    /* lane 3 */
    vpermilpd $1, %xmm0, %xmm0
    vaddpd  %xmm0, %xmm6, %xmm6
    jmp     add_done
add_lane0:
    vaddsd  %xmm0, %xmm5, %xmm5
    jmp     add_done
add_lane1:
    vpermilpd $1, %xmm0, %xmm0
    vaddpd  %xmm0, %xmm5, %xmm5
    jmp     add_done
add_lane2:
    vaddsd  %xmm0, %xmm6, %xmm6
    jmp     add_done
add_done:
    addq    $8, %r12
    addq    $8, %r13
    incq    %r14
    cmpq    %r14, %rdi
    jl      inner2_scalar
inner2_done:
    movq    %r10, %rax          /* restore i */

    /* Combine accumulators and horizontal sum */
    vinsertf128 $1, %xmm6, %ymm5, %ymm5
    vextractf128 $1, %ymm5, %xmm6
    vaddpd  %xmm6, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vmovsd  %xmm5, (%r8,%rax,8)

    /* Next row */
    leaq    (%r11,%rdi,8), %r11
    incq    %rax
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
