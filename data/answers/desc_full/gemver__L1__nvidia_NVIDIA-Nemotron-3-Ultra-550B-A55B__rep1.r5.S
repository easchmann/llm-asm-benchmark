.section .text
.global gemver
.type gemver, @function
.p2align 4

gemver:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack layout after 6 pushes (48 bytes) + return address (8 bytes):
    # 0(%rsp)   saved rbx
    # 8(%rsp)   saved rbp
    # 16(%rsp)  saved r12
    # 24(%rsp)  saved r13
    # 32(%rsp)  saved r14
    # 40(%rsp)  saved r15
    # 48(%rsp)  return address
    # 56(%rsp)  w (1st stack arg)
    # 64(%rsp)  x (2nd stack arg)
    # 72(%rsp)  y (3rd stack arg)
    # 80(%rsp)  z (4th stack arg)

    # Save alpha, beta in caller-saved xmm registers
    vmovapd %xmm0, %xmm2        # alpha
    vmovapd %xmm1, %xmm3        # beta

    # Register arguments:
    # %rdi = n, %xmm0 = alpha, %xmm1 = beta, %rsi = A, %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2
    movq    %rdi, %r15          # %r15 = n
    movq    %rsi, %r14          # %r14 = A_base
    movq    %rdi, %rbp
    shlq    $3, %rbp            # %rbp = stride = n*8

    # Load stack-resident arrays that are used in multiple steps
    movq    64(%rsp), %r11      # %r11 = x
    movq    72(%rsp), %r12      # %r12 = y

    # Compute vector limits (multiple of 4 and unrolled limit)
    movq    %r15, %rsi
    andq    $-4, %rsi           # %rsi = vec_limit (elements, multiple of 4)
    movq    %rsi, %rdi
    subq    $16, %rdi           # %rdi = unrolled_limit (vec_limit - 16)

    # ============================================================
    # Step 1: A[i][j] += u1[i] * v1[j] + u2[i] * v2[j]
    # ============================================================
    movq    %r14, %r13          # %r13 = row_ptr (starts at A_base)
    xorq    %rbx, %rbx          # %rbx = i

.p2align 4
.step1_i_loop:
    # Load u1[i] and u2[i], broadcast to ymm0, ymm1
    vmovsd  (%rdx,%rbx,8), %xmm4
    vmovsd  (%r8,%rbx,8), %xmm5
    vbroadcastsd %xmm4, %ymm0
    vbroadcastsd %xmm5, %ymm1

    # Vectorized j loop
    xorq    %rax, %rax          # j = 0 (element index)
    cmpq    %rdi, %rax
    jge     .step1_remainder_vec

.p2align 4
.step1_unrolled:
    # First vector (offset 0)
    vmovupd (%rcx,%rax,8), %ymm2
    vmovupd (%r9,%rax,8), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd (%r13,%rax,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%rax,8)

    # Second vector (offset 4 elements = 32 bytes)
    vmovupd 32(%rcx,%rax,8), %ymm2
    vmovupd 32(%r9,%rax,8), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd 32(%r13,%rax,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, 32(%r13,%rax,8)

    # Third vector (offset 8 elements = 64 bytes)
    vmovupd 64(%rcx,%rax,8), %ymm2
    vmovupd 64(%r9,%rax,8), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd 64(%r13,%rax,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, 64(%r13,%rax,8)

    # Fourth vector (offset 12 elements = 96 bytes)
    vmovupd 96(%rcx,%rax,8), %ymm2
    vmovupd 96(%r9,%rax,8), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd 96(%r13,%rax,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, 96(%r13,%rax,8)

    addq    $16, %rax
    cmpq    %rdi, %rax
    jl      .step1_unrolled

.p2align 4
.step1_remainder_vec:
    cmpq    %rsi, %rax
    jge     .step1_scalar
    vmovupd (%rcx,%rax,8), %ymm2
    vmovupd (%r9,%rax,8), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd (%r13,%rax,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .step1_remainder_vec

.p2align 4
.step1_scalar:
    cmpq    %r15, %rax
    jge     .step1_i_next
    vmovsd  (%rcx,%rax,8), %xmm2
    vmovsd  (%r9,%rax,8), %xmm3
    vmulsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm5, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  (%r13,%rax,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r13,%rax,8)
    incq    %rax
    jmp     .step1_scalar

.p2align 4
.step1_i_next:
    incq    %rbx
    addq    %rbp, %r13                  # row_ptr += stride
    cmpq    %r15, %rbx
    jl      .step1_i_loop

    # ============================================================
    # Step 2: x[i] += beta * sum_j A[j][i] * y[j]
    # ============================================================
    movq    %r14, %r13          # %r13 = row_ptr (starts at A_base)
    xorq    %rbx, %rbx          # %rbx = j

.p2align 4
.step2_j_loop:
    # beta * y[j] -> broadcast to ymm0
    vmovsd  (%r12,%rbx,8), %xmm0        # y[j]
    vmulsd  %xmm3, %xmm0, %xmm0         # beta * y[j]
    vbroadcastsd %xmm0, %ymm0

    # Vectorized i loop
    xorq    %rax, %rax                  # i = 0
    cmpq    %rdi, %rax
    jge     .step2_remainder_vec

.p2align 4
.step2_unrolled:
    # First vector (offset 0)
    vmovupd (%r13,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r11,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)

    # Second vector (offset 32)
    vmovupd 32(%r13,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd 32(%r11,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, 32(%r11,%rax,8)

    # Third vector (offset 64)
    vmovupd 64(%r13,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd 64(%r11,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, 64(%r11,%rax,8)

    # Fourth vector (offset 96)
    vmovupd 96(%r13,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd 96(%r11,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, 96(%r11,%rax,8)

    addq    $16, %rax
    cmpq    %rdi, %rax
    jl      .step2_unrolled

.p2align 4
.step2_remainder_vec:
    cmpq    %rsi, %rax
    jge     .step2_scalar
    vmovupd (%r13,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r11,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .step2_remainder_vec

.p2align 4
.step2_scalar:
    cmpq    %r15, %rax
    jge     .step2_j_next
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r11,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)
    incq    %rax
    jmp     .step2_scalar

.p2align 4
.step2_j_next:
    incq    %rbx
    addq    %rbp, %r13                  # row_ptr += stride
    cmpq    %r15, %rbx
    jl      .step2_j_loop

    # ============================================================
    # Step 3: x[i] += z[i]
    # ============================================================
    # Load z pointer (reuse r12 since y no longer needed)
    movq    80(%rsp), %r12      # %r12 = z

    xorq    %rax, %rax
    cmpq    %rdi, %rax
    jge     .step3_scalar

.p2align 4
.step3_unrolled:
    vmovupd (%r11,%rax,8), %ymm0
    vmovupd (%r12,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)

    vmovupd 32(%r11,%rax,8), %ymm0
    vmovupd 32(%r12,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, 32(%r11,%rax,8)

    vmovupd 64(%r11,%rax,8), %ymm0
    vmovupd 64(%r12,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, 64(%r11,%rax,8)

    vmovupd 96(%r11,%rax,8), %ymm0
    vmovupd 96(%r12,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, 96(%r11,%rax,8)

    addq    $16, %rax
    cmpq    %rdi, %rax
    jl      .step3_unrolled

.p2align 4
.step3_remainder_vec:
    cmpq    %rsi, %rax
    jge     .step3_scalar
    vmovupd (%r11,%rax,8), %ymm0
    vmovupd (%r12,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .step3_remainder_vec

.p2align 4
.step3_scalar:
    cmpq    %r15, %rax
    jge     .step3_done
    vmovsd  (%r11,%rax,8), %xmm0
    vmovsd  (%r12,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    incq    %rax
    jmp     .step3_scalar

.p2align 4
.step3_done:

    # ============================================================
    # Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ============================================================
    movq    56(%rsp), %r10      # %r10 = w (from stack)
    movq    %r14, %r13          # %r13 = row_ptr (starts at A_base)
    xorq    %rbx, %rbx          # %rbx = i

.p2align 4
.step4_i_loop:
    # Four accumulators for unrolled dot product
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rax, %rax                  # j = 0
    cmpq    %rdi, %rax
    jge     .step4_remainder_vec

.p2align 4
.step4_unrolled:
    # First vector -> accumulate into ymm0
    vmovupd (%r13,%rax,8), %ymm4
    vmovupd (%r11,%rax,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    # Second vector -> accumulate into ymm1
    vmovupd 32(%r13,%rax,8), %ymm4
    vmovupd 32(%r11,%rax,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    # Third vector -> accumulate into ymm2
    vmovupd 64(%r13,%rax,8), %ymm4
    vmovupd 64(%r11,%rax,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    # Fourth vector -> accumulate into ymm3
    vmovupd 96(%r13,%rax,8), %ymm4
    vmovupd 96(%r11,%rax,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $16, %rax
    cmpq    %rdi, %rax
    jl      .step4_unrolled

.p2align 4
.step4_remainder_vec:
    cmpq    %rsi, %rax
    jge     .step4_scalar
    vmovupd (%r13,%rax,8), %ymm4
    vmovupd (%r11,%rax,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .step4_remainder_vec

.p2align 4
.step4_scalar:
    # Scalar tail accumulation in xmm4
    vxorpd  %xmm4, %xmm4, %xmm4
    cmpq    %r15, %rax
    jge     .step4_accum_done
.step4_scalar_loop:
    vmovsd  (%r13,%rax,8), %xmm5
    vmovsd  (%r11,%rax,8), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    incq    %rax
    cmpq    %r15, %rax
    jl      .step4_scalar_loop

.p2align 4
.step4_accum_done:
    # Sum the four vector accumulators
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0         # xmm0[0] = sum of 4 lanes

    # Add scalar tail
    vaddsd  %xmm4, %xmm0, %xmm0

    # Multiply by alpha
    vmulsd  %xmm2, %xmm0, %xmm0

    # w[i] += alpha * sum
    vmovsd  (%r10,%rbx,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%rbx,8)

    # Next i
    incq    %rbx
    addq    %rbp, %r13                  # row_ptr += stride
    cmpq    %r15, %rbx
    jl      .step4_i_loop

    # ============================================================
    # Epilogue: restore callee-saved registers and return
    # ============================================================
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemver, .-gemver
