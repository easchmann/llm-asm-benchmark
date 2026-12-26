.section .text
.global bicg
.type bicg, @function

bicg:
    # Arguments (System V AMD64 ABI):
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # [rsp+8] = r

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %r10        # r10 = m
    movq    %rsi, %r11        # r11 = n
    movq    %rdx, %r12        # r12 = A
    movq    %rcx, %r13        # r13 = s
    movq    %r8,  %r14        # r14 = q
    movq    %r9,  %r15        # r15 = p
    movq    16(%rbp), %r8     # r8  = r (from stack)

    # Early exit if m <= 0 or n <= 0
    testq   %r10, %r10
    jle     .L_epilogue
    testq   %r11, %r11
    jle     .L_epilogue

    # --- Zero vector s (size m) ---
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r13, %rdi        # rdi = s (destination)
    movq    %r10, %rcx        # rcx = m
    shrq    $3, %rcx          # rcx = m / 4 (number of YMM stores)
    testq   %rcx, %rcx
    jz      .L_zero_s_rem
.L_zero_s_vec:
    vmovapd %ymm0, (%rdi)
    vmovapd %ymm0, 32(%rdi)
    vmovapd %ymm0, 64(%rdi)
    vmovapd %ymm0, 96(%rdi)
    addq    $128, %rdi
    decq    %rcx
    jnz     .L_zero_s_vec
.L_zero_s_rem:
    movq    %r10, %rcx
    andq    $3, %rcx          # rcx = m % 4
    testq   %rcx, %rcx
    jz      .L_zero_s_done
.L_zero_s_scalar:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jnz     .L_zero_s_scalar
.L_zero_s_done:

    # --- Main Computation ---
    # r10 = m, r11 = n, r12 = A, r13 = s, r14 = q, r15 = p, r8 = r
    xorq    %rax, %rax        # rax = i (row index)

.L_outer_loop:
    cmpq    %r11, %rax
    jge     .L_epilogue       # if i >= n, done

    # Load r[i] and broadcast to YMM
    vmovsd  (%r8,%rax,8), %xmm4
    vbroadcastsd %xmm4, %ymm4     # ymm4 = [r[i], r[i], r[i], r[i]]

    # Compute row start pointer: A + i * m
    imulq   %r10, %rax, %rdx      # rdx = i * m
    leaq    (%r12,%rdx,8), %rdx   # rdx = &A[i*m] (row i start)

    movq    %r15, %rsi            # rsi = p (read-only)
    movq    %r13, %rdi            # rdi = s (read/write)

    # Accumulators for q[i] (4 partial sums)
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %r10, %rcx
    shrq    $4, %rcx              # rcx = m / 4 (iterations of 4 doubles)
    testq   %rcx, %rcx
    jz      .L_inner_rem

.L_inner_vec:
    # Load 4 doubles from A (row i) -> ymm5
    vmovapd (%rdx), %ymm5
    # Load 4 doubles from p -> ymm6
    vmovapd (%rsi), %ymm6

    # q_acc += A * p
    vmulpd  %ymm6, %ymm5, %ymm7
    vaddpd  %ymm7, %ymm0, %ymm0

    # s += r[i] * A
    vmulpd  %ymm4, %ymm5, %ymm7
    vaddpd  (%rdi), %ymm7, %ymm7
    vmovapd %ymm7, (%rdi)

    addq    $32, %rdx             # A += 4*8
    addq    $32, %rsi             # p += 4*8
    addq    $32, %rdi             # s += 4*8
    decq    %rcx
    jnz     .L_inner_vec

.L_inner_rem:
    # Handle remainder (m % 4) elements scalar
    movq    %r10, %rcx
    andq    $3, %rcx              # rcx = m % 4
    testq   %rcx, %rcx
    jz      .L_inner_done

.L_inner_scalar:
    vmovsd  (%rdx), %xmm5         # A_ij
    vmovsd  (%rsi), %xmm6         # p_j

    # q_acc (low of ymm0) += A_ij * p_j
    vmulsd  %xmm6, %xmm5, %xmm7
    vaddsd  %xmm7, %xmm0, %xmm0

    # s_j += r[i] * A_ij
    vmulsd  %xmm4, %xmm5, %xmm7   # xmm4 has r[i] in low lane
    vaddsd  (%rdi), %xmm7, %xmm7
    vmovsd  %xmm7, (%rdi)

    addq    $8, %rdx
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .L_inner_scalar

.L_inner_done:
    # Horizontal reduction of ymm0 to get q[i]
    # ymm0 = [s0, s1, s2, s3]
    vhaddpd %ymm0, %ymm0, %ymm0   # -> [s0+s1, s2+s3, s0+s1, s2+s3]
    vhaddpd %ymm0, %ymm0, %ymm0   # -> [s0+s1+s2+s3, ...]
    vmovsd  %xmm0, (%r14,%rax,8)  # Store q[i]

    incq    %rax                  # i++
    jmp     .L_outer_loop

.L_epilogue:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size bicg, .-bicg
