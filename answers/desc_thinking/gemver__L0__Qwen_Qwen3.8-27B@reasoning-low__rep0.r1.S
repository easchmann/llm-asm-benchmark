	.globl gemver
	.type gemver, @function
	.text

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    subq    $16, %rsp

    # Save alpha and beta
    movsd   %xmm0, (%rsp)       # alpha
    movsd   %xmm1, 8(%rsp)      # beta

    # Load arguments into callee-saved registers
    movq    %rdi, %rbx           # n
    movq    %rcx, %r12           # A
    movq    %r8, %r13            # u1
    movq    %r9, %r14            # v1
    movq    16(%rbp), %r15       # u2

    # Precompute row stride in bytes
    movq    %rbx, %r8
    salq    $3, %r8              # r8 = n*8

    # ==========================================================
    # STEP 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ==========================================================
    movq    24(%rbp), %r10       # r10 = v2
    movq    $0, %rcx             # i = 0
    movq    %r12, %r11           # row_ptr = A

    .Lstep1_i:
    cmpq    %rcx, %rbx
    jge     .Lstep1_done

    vbroadcastsd (%r13, %rcx, 8), %ymm0   # u1[i] broadcast
    vbroadcastsd (%r15, %rcx, 8), %ymm1   # u2[i] broadcast

    movq    %r14, %rdi           # v1_ptr
    movq    %r10, %rsi           # v2_ptr
    movq    %rbx, %r9            # j_remaining
    movq    %r11, %rdx           # row working ptr

    .Lstep1_j:
    cmpq    $8, %r9
    jl      .Lstep1_j_tail

    vmovapd (%rdi), %ymm2
    vmovapd (%rsi), %ymm3
    vmulpd  %ymm2, %ymm0, %ymm4
    vmulpd  %ymm3, %ymm1, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovapd (%rdx), %ymm6
    vaddpd  %ymm6, %ymm5, %ymm6
    vmovapd %ymm6, (%rdx)
    addq    $64, %rdi
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %r9
    jmp     .Lstep1_j

    .Lstep1_j_tail:
    testq   %r9, %r9
    jz      .Lstep1_j_end

    .Lstep1_j_scalar:
    testq   %r9, %r9
    jz      .Lstep1_j_end
    movsd   (%rdi), %xmm2
    movsd   (%rsi), %xmm3
    mulsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    vaddsd  (%rdx), %xmm3, %xmm3
    movsd   %xmm3, (%rdx)
    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r9
    jmp     .Lstep1_j_scalar
    .Lstep1_j_end:

    addq    %r8, %r11            # row_ptr += n*8
    incq    %rcx
    jmp     .Lstep1_i

    .Lstep1_done:

    # ==========================================================
    # STEP 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    # ==========================================================
    movq    40(%rbp), %r13       # x ptr
    movq    48(%rbp), %r14       # y ptr
    vbroadcastsd 8(%rsp), %ymm1  # beta broadcast
    movq    $0, %r10             # i0 = 0

    .Lstep2_outer:
    cmpq    %r10, %rbx
    jge     .Lstep2_done

    movq    %rbx, %r11
    subq    %r10, %r11
    cmpq    $8, %r11
    jl      .Lstep2_tail

    vmovapd (%r13, %r10, 8), %ymm0   # x_vec

    leaq    (%r12, %r10, 8), %r11   # a_ptr = A + i0*8
    movq    %rbx, %rcx               # j count = n
    movq    %r14, %rdx               # y_ptr

    .Lstep2_j:
    vmovapd (%r11), %ymm2
    vbroadcastsd (%rdx), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm3, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    %r8, %r11
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lstep2_j

    vmovapd %ymm0, (%r13, %r10, 8)
    addq    $8, %r10
    jmp     .Lstep2_outer

    .Lstep2_tail:
    movq    %r10, %rcx
    .Lstep2_tail_i:
    cmpq    %rcx, %rbx
    jge     .Lstep2_done

    xorpd   %xmm2, %xmm2
    leaq    (%r12, %rcx, 8), %r11
    movq    %rbx, %r9
    movq    %r14, %rdx

    .Lstep2_tail_dot:
    movsd   (%r11), %xmm3
    movsd   (%rdx), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    addq    %r8, %r11
    addq    $8, %rdx
    decq    %r9
    jnz     .Lstep2_tail_dot

    movsd   8(%rsp), %xmm3
    mulsd   %xmm2, %xmm3
    vaddsd  (%r13, %rcx, 8), %xmm3, %xmm3
    movsd   %xmm3, (%r13, %rcx, 8)

    incq    %rcx
    jmp     .Lstep2_tail_i

    .Lstep2_done:

    # ==========================================================
    # STEP 3: x[i] += z[i]
    # ==========================================================
    movq    40(%rbp), %r13       # x ptr
    movq    56(%rbp), %r14       # z ptr
    movq    %rbx, %rcx
    movq    %r13, %rdx
    movq    %r14, %r9

    .Lstep3_vec:
    cmpq    $8, %rcx
    jl      .Lstep3_tail
    vmovapd (%rdx), %ymm0
    vmovapd (%r9), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovapd %ymm1, (%rdx)
    addq    $64, %rdx
    addq    $64, %r9
    subq    $8, %rcx
    jmp     .Lstep3_vec

    .Lstep3_tail:
    testq   %rcx, %rcx
    jz      .Lstep3_done
    movsd   (%rdx), %xmm0
    addsd   (%r9), %xmm0
    movsd   %xmm0, (%rdx)
    addq    $8, %rdx
    addq    $8, %r9
    decq    %rcx
    jmp     .Lstep3_tail
    .Lstep3_done:

    # ==========================================================
    # STEP 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    # ==========================================================
    movq    32(%rbp), %r13       # w ptr
    movq    40(%rbp), %r14       # x ptr
    movq    %r12, %r11           # row_ptr = A
    movq    $0, %rcx             # i = 0

    .Lstep4_i:
    cmpq    %rcx, %rbx
    jge     .Lstep4_done

    vxorpd  %ymm0, %ymm0, %ymm0  # acc = 0
    movq    %r14, %rdx           # x_ptr
    movq    %rbx, %r9            # j_remaining

    .Lstep4_j:
    cmpq    $8, %r9
    jl      .Lstep4_j_tail

    vmovapd (%r11), %ymm1
    vmovapd (%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $64, %r11
    addq    $64, %rdx
    subq    $8, %r9
    jmp     .Lstep4_j

    .Lstep4_j_tail:
    xorpd   %xmm3, %xmm3
    .Lstep4_j_scalar:
    testq   %r9, %r9
    jz      .Lstep4_reduce
    movsd   (%r11), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm3
    addq    $8, %r11
    addq    $8, %rdx
    decq    %r9
    jmp     .Lstep4_j_scalar

    .Lstep4_reduce:
    vextractf128 $1, %ymm0, %xmm1
    addpd   %xmm1, %xmm0
    movhlps %xmm0, %xmm1
    addsd   %xmm1, %xmm0
    addsd   %xmm3, %xmm0

    movsd   (%rsp), %xmm1        # alpha
    mulsd   %xmm0, %xmm1
    vaddsd  (%r13, %rcx, 8), %xmm1, %xmm1
    movsd   %xmm1, (%r13, %rcx, 8)

    incq    %rcx
    jmp     .Lstep4_i

    .Lstep4_done:

    vzeroupper
    addq    $16, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret
