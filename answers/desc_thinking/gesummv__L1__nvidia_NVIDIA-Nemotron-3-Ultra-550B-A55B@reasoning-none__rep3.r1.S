.section .text
.global gesummv
.type gesummv, @function
gesummv:
    # Register usage (System V ABI):
    # RDI = n (long)
    # RSI = alpha (double) - passed in XMM1
    # RDX = beta (double)  - passed in XMM2
    # RCX = A (const double*)
    # R8  = B (const double*)
    # R9  = tmp (double*)
    # Stack: x (const double*) at 8(%rsp), y (double*) at 16(%rsp) relative to frame base

    # Save callee-saved registers (6 pushes = 48 bytes)
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments into callee-saved registers
    movq    %rdi, %r13        # r13 = n
    movq    %rcx, %r14        # r14 = A
    movq    %r8,  %r15        # r15 = B
    movq    %r9,  %r12        # r12 = tmp
    # Stack layout after 6 pushes (RSP points to saved R15):
    # 0(%rsp)   = saved R15
    # 8(%rsp)   = saved R14
    # 16(%rsp)  = saved R13
    # 24(%rsp)  = saved R12
    # 32(%rsp)  = saved RBX
    # 40(%rsp)  = saved RBP
    # 48(%rsp)  = return address
    # 56(%rsp)  = x (1st stack arg)
    # 64(%rsp)  = y (2nd stack arg)
    movq    56(%rsp), %r10    # r10 = x
    movq    64(%rsp), %r11    # r11 = y

    # Broadcast alpha and beta to YMM registers
    # alpha is in XMM1 (RSI), beta in XMM2 (RDX)
    vbroadcastsd %xmm1, %ymm3 # ymm3 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm2, %ymm4 # ymm4 = [beta, beta, beta, beta]

    # Initialize row pointers for A and B
    movq    %r14, %rbp        # rowA = A
    movq    %r15, %rbx        # rowB = B
    xorq    %rax, %rax        # i = 0

.L_outer_loop:
    cmpq    %r13, %rax
    jge     .L_done

    # Initialize accumulators for A*x and B*x
    vxorpd  %ymm0, %ymm0, %ymm0   # sumA = 0
    vxorpd  %ymm1, %ymm1, %ymm1   # sumB = 0

    # Inner loop over j (vectorized by 4)
    xorq    %rcx, %rcx        # j = 0
.L_inner_loop_vec:
    cmpq    %r13, %rcx
    jge     .L_inner_loop_vec_done

    # Load 4 elements of x[j:j+3]
    vmovupd (%r10, %rcx, 8), %ymm5

    # Load 4 elements of A[i][j:j+3] and B[i][j:j+3]
    vmovupd (%rbp, %rcx, 8), %ymm6
    vmovupd (%rbx, %rcx, 8), %ymm7

    # sumA += A * x (FMA: sumA = A*x + sumA)
    vfmadd231pd %ymm5, %ymm6, %ymm0
    # sumB += B * x
    vfmadd231pd %ymm5, %ymm7, %ymm1

    addq    $4, %rcx
    jmp     .L_inner_loop_vec

.L_inner_loop_vec_done:
    # Horizontal sum of ymm0 (sumA)
    vhaddpd %ymm0, %ymm0, %ymm0               # [a0+a1, a2+a3, a0+a1, a2+a3]
    vperm2f128 $0x1, %ymm0, %ymm0, %ymm5      # swap 128-bit halves -> [a2+a3, a0+a1, ...]
    vaddpd  %ymm5, %ymm0, %ymm0               # [sumA, sumA, sumA, sumA]
    vmovsd  %xmm0, (%r12, %rax, 8)            # tmp[i] = sumA

    # Horizontal sum of ymm1 (sumB)
    vhaddpd %ymm1, %ymm1, %ymm1
    vperm2f128 $0x1, %ymm1, %ymm1, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1               # [sumB, sumB, sumB, sumB] in low 128

    # Compute y[i] = alpha * tmp[i] + beta * sumB
    # tmp[i] is in xmm0 (low 64 of ymm0). Broadcast to YMM.
    vbroadcastsd %xmm0, %ymm5                 # ymm5 = [tmp[i], ...]
    vmulpd  %ymm3, %ymm5, %ymm5               # ymm5 = alpha * tmp[i]
    vfmadd231pd %ymm4, %ymm1, %ymm5           # ymm5 += beta * sumB
    vmovsd  %xmm5, (%r11, %rax, 8)            # y[i] = result

    # Increment row pointers for next row (row += n * sizeof(double))
    leaq    (%rbp, %r13, 8), %rbp             # rowA += n*8
    leaq    (%rbx, %r13, 8), %rbx             # rowB += n*8

    incq    %rax
    jmp     .L_outer_loop

.L_done:
    # Restore callee-saved registers (reverse order)
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gesummv, .-gesummv
