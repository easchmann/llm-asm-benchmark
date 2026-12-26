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

    # Save alpha and beta to stack
    movsd   %xmm0, (%rsp)       # alpha at 0(%rsp)
    movsd   %xmm1, 8(%rsp)      # beta at 8(%rsp)

    # System V ABI argument mapping:
    # %rdi = n, %xmm0 = alpha, %xmm1 = beta
    # %rsi = A, %rdx = u1, %rcx = v1
    # %r8 = u2, %r9 = v2
    # 16(%rbp) = w, 24(%rbp) = x, 32(%rbp) = y, 40(%rbp) = z

    movq    %rdi, %rbx           # rbx = n
    movq    %rsi, %r12           # r12 = A
    movq    %rdx, %r13           # r13 = u1
    movq    %rcx, %r14           # r14 = v1
    movq    %r8,  %r15           # r15 = u2
    movq    %r9,  %r8            # r8 = v2

    # Precompute row stride in bytes: n*8
    movq    %rbx, %r9
    salq    $3, %r9              # r9 = n*8 (bytes per row)

    # ==========================================================
    # STEP 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ==========================================================
    movq    $0, %rcx             # i = 0
    movq    %r12, %r11           # row_ptr = A

.Lstep1_i:
    cmpq    %rcx, %rbx           # n - i
    jle     .Lstep1_done         # if i >= n, done

    # Broadcast u1[i] and u2[i]
    vbroadcastsd (%r13, %rcx, 8), %ymm0   # ymm0 = u1[i]
    vbroadcastsd (%r15, %rcx, 8), %ymm1   # ymm1 = u2[i]

    movq    %r14, %rdi           # v1_ptr
    movq    %r8,  %rsi           # v2_ptr
    movq    %rbx, %r10           # j_remaining
    movq    %r11, %rdx           # row working ptr

.Lstep1_j:
    cmpq    $8, %r10
    jl      .Lstep1_j_tail

    vmovupd (%rdi), %ymm2
    vmovupd (%rsi), %ymm3
    vmulpd  %ymm2, %ymm0, %ymm4
    vmulpd  %ymm3, %ymm1, %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd (%rdx), %ymm6
    vaddpd  %ymm6, %ymm5, %ymm6
    vmovupd %ymm6, (%rdx)
    addq    $64, %rdi
    addq    $64, %rsi
    addq    $64, %rdx
    subq    $8, %r10
    jmp     .Lstep1_j

.Lstep1_j_tail:
    testq   %r10, %r10
    jz      .Lstep1_j_end

.Lstep1_j_scalar:
    testq   %r10, %r10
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
    decq    %r10
    jmp     .Lstep1_j_scalar
.Lstep1_j_end:

    addq    %r9, %r11            # row_ptr += n*8
    incq    %rcx
    jmp     .Lstep1_i

.Lstep1_done:

    # ==========================================================
    # STEP 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    # ==========================================================
    movq    24(%rbp), %r13       # r13 = x ptr
    movq    32(%rbp), %r14       # r14 = y ptr
    vbroadcastsd 8(%rsp), %ymm1  # ymm1 = beta (broadcast)
    movq    $0, %r10             # i0 = 0

.Lstep2_outer:
    cmpq    %r10, %rbx           # n - i0
    jle     .Lstep2_done         # if i0 >= n, done

    movq    %rbx, %r11
    subq    %r10, %r11
    cmpq    $8, %r11
    jl      .Lstep2_tail

    vmovupd (%r13, %r10, 8), %ymm0   # x_vec = x[i0..i0+7]

    leaq    (%r12, %r10, 8), %r11   # a_ptr = A + i0*8
    movq    %rbx, %rcx               # j count = n
    movq    %r14, %rdx               # y_ptr

.Lstep2_j:
    vmovupd (%r11), %ymm2
    vbroadcastsd (%rdx), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3     # A[j*n+i0..i0+7] * y[j]
    vmulpd  %ymm3, %ymm1, %ymm3     # * beta
    vaddpd  %ymm3, %ymm0, %ymm0     # accumulate
    addq    %r9, %r11               # a_ptr += n*8
    addq    $8, %rdx                # y_ptr += 8
    decq    %rcx
    jnz     .Lstep2_j

    vmovupd %ymm0, (%r13, %r10, 8)
    addq    $8, %r10
    jmp     .Lstep2_outer

.Lstep2_tail:
    movq    %r10, %rcx
.Lstep2_tail_i:
    cmpq    %rcx, %rbx           # n - rcx
    jle     .Lstep2_done         # if rcx >= n, done

    xorpd   %xmm2, %xmm2
    leaq    (%r12, %rcx, 8), %r11
    movq    %rbx, %r10
    movq    %r14, %rdx

.Lstep2_tail_dot:
    movsd   (%r11), %xmm3
    movsd   (%rdx), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    addq    %r9, %r11
    addq    $8, %rdx
    decq    %r10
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
    movq    24(%rbp), %r13       # r13 = x ptr
    movq    40(%rbp), %r14       # r14 = z ptr
    movq    %rbx, %rcx
    movq    %r13, %rdx
    movq    %r14, %r8

.Lstep3_vec:
    cmpq    $8, %rcx
    jl      .Lstep3_tail
    vmovupd (%rdx), %ymm0
    vmovupd (%r8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)
    addq    $64, %rdx
    addq    $64, %r8
    subq    $8, %rcx
    jmp     .Lstep3_vec

.Lstep3_tail:
    testq   %rcx, %rcx
    jz      .Lstep3_done
.Lstep3_tail_loop:
    testq   %rcx, %rcx
    jz      .Lstep3_done
    movsd   (%rdx), %xmm0
    addsd   (%r8), %xmm0
    movsd   %xmm0, (%rdx)
    addq    $8, %rdx
    addq    $8, %r8
    decq    %rcx
    jmp     .Lstep3_tail_loop
.Lstep3_done:

    # ==========================================================
    # STEP 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    # ==========================================================
    movq    16(%rbp), %r13       # r13 = w ptr
    movq    24(%rbp), %r14       # r14 = x ptr
    movq    %r12, %r11           # row_ptr = A
    movq    $0, %rcx             # i = 0

.Lstep4_i:
    cmpq    %rcx, %rbx           # n - i
    jle     .Lstep4_done         # if i >= n, done

    vxorpd  %ymm0, %ymm0, %ymm0  # acc = 0
    movq    %r14, %rdx           # x_ptr
    movq    %rbx, %r10           # j_remaining

.Lstep4_j:
    cmpq    $8, %r10
    jl      .Lstep4_j_tail

    vmovupd (%r11), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $64, %r11
    addq    $64, %rdx
    subq    $8, %r10
    jmp     .Lstep4_j

.Lstep4_j_tail:
    xorpd   %xmm3, %xmm3
.Lstep4_j_scalar:
    testq   %r10, %r10
    jz      .Lstep4_reduce
    movsd   (%r11), %xmm1
    movsd   (%rdx), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm3
    addq    $8, %r11
    addq    $8, %rdx
    decq    %r10
    jmp     .Lstep4_j_scalar

.Lstep4_reduce:
    vextractf128 $1, %ymm0, %xmm1
    addpd   %xmm1, %xmm0
    haddpd  %xmm0, %xmm0
    haddpd  %xmm0, %xmm0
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
