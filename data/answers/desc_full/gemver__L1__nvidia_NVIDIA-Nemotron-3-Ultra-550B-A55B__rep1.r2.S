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

    # Load stack arguments: w, x, y, z
    # After 6 pushes (48 bytes) + return address (8): w at 56(%rsp), x at 64, y at 72, z at 80
    movq    56(%rsp), %r10      # w
    movq    64(%rsp), %r11      # x
    movq    72(%rsp), %r12      # y
    movq    80(%rsp), %r13      # z

    # Save alpha, beta in xmm6, xmm7
    vmovapd %xmm0, %xmm6        # alpha
    vmovapd %xmm1, %xmm7        # beta

    # Register arguments:
    # %rdi = n, %xmm0 = alpha, %xmm1 = beta, %rsi = A, %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2
    movq    %rdi, %r15          # %r15 = n
    movq    %rsi, %r14          # %r14 = row_ptr (starts at A)
    movq    %rdi, %rbp
    shlq    $3, %rbp            # %rbp = stride = n*8

    # Compute vector_limit_bytes = (n & ~3) * 8
    movq    %r15, %rdi
    andq    $-4, %rdi           # %rdi = vector_limit (elements)
    shlq    $3, %rdi            # %rdi = vector_limit_bytes

    # Initialize i = 0
    xorq    %rbx, %rbx

    # ============================================================
    # Step 1: A[i][j] += u1[i] * v1[j] + u2[i] * v2[j]
    # ============================================================
.p2align 4
.step1_i_loop:
    # Load u1[i] and u2[i], broadcast to ymm2, ymm3
    vmovsd  (%rdx,%rbx,8), %xmm2
    vmovsd  (%r8,%rbx,8), %xmm3
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3

    # Vectorized j loop
    xorq    %rax, %rax          # j_byte = 0
    testq   %rdi, %rdi
    jz      .step1_j_scalar

    # Prepare unrolled limit: rsi = vector_limit_bytes - 128 (for 4-vector unrolling)
    movq    %rdi, %rsi
    subq    $128, %rsi

.p2align 4
.step1_j_vec_unrolled:
    cmpq    %rsi, %rax
    jg      .step1_j_vec_remainder

    # First vector (offset 0)
    vmovupd (%rcx,%rax,8), %ymm4        # v1[j:j+3]
    vmovupd (%r9,%rax,8), %ymm5         # v2[j:j+3]
    vmulpd  %ymm2, %ymm4, %ymm4         # u1[i]*v1
    vmulpd  %ymm3, %ymm5, %ymm5         # u2[i]*v2
    vaddpd  %ymm5, %ymm4, %ymm4         # u1*v1 + u2*v2
    vmovupd (%r14,%rax,8), %ymm5        # A[i][j:j+3]
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)        # store back

    # Second vector (offset 32)
    vmovupd 32(%rcx,%rax,8), %ymm4
    vmovupd 32(%r9,%rax,8), %ymm5
    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd 32(%r14,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, 32(%r14,%rax,8)

    # Third vector (offset 64)
    vmovupd 64(%rcx,%rax,8), %ymm4
    vmovupd 64(%r9,%rax,8), %ymm5
    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd 64(%r14,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, 64(%r14,%rax,8)

    # Fourth vector (offset 96)
    vmovupd 96(%rcx,%rax,8), %ymm4
    vmovupd 96(%r9,%rax,8), %ymm5
    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd 96(%r14,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, 96(%r14,%rax,8)

    addq    $128, %rax
    jmp     .step1_j_vec_unrolled

.p2align 4
.step1_j_vec_remainder:
    cmpq    %rdi, %rax
    jge     .step1_j_scalar
    vmovupd (%rcx,%rax,8), %ymm4
    vmovupd (%r9,%rax,8), %ymm5
    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd (%r14,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq    $32, %rax
    jmp     .step1_j_vec_remainder

.p2align 4
.step1_j_scalar:
    cmpq    %r15, %rax
    jge     .step1_i_next
    vmovsd  (%rcx,%rax,8), %xmm4
    vmovsd  (%r9,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%r14,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%rax,8)
    incq    %rax
    jmp     .step1_j_scalar

.p2align 4
.step1_i_next:
    incq    %rbx
    addq    %rbp, %r14                  # row_ptr += stride
    cmpq    %r15, %rbx
    jl      .step1_i_loop

    # ============================================================
    # Step 2: x[i] += beta * sum_j A[j][i] * y[j]
    # ============================================================
    movq    %rsi, %r14                  # row_ptr = A (for j=0)
    xorq    %rbx, %rbx                  # j = 0

.p2align 4
.step2_j_loop:
    # beta * y[j] -> broadcast to ymm0
    vmovsd  (%r12,%rbx,8), %xmm0        # y[j]
    vmulsd  %xmm7, %xmm0, %xmm0         # beta * y[j]
    vbroadcastsd %xmm0, %ymm0

    # Vectorized i loop
    xorq    %rax, %rax                  # i_byte = 0
    testq   %rdi, %rdi
    jz      .step2_i_scalar

    # Unrolled limit
    movq    %rdi, %rsi
    subq    $128, %rsi

.p2align 4
.step2_i_vec_unrolled:
    cmpq    %rsi, %rax
    jg      .step2_i_vec_remainder

    # First vector (offset 0)
    vmovupd (%r14,%rax,8), %ymm4        # A[j][i:i+3]
    vmulpd  %ymm0, %ymm4, %ymm4         # beta*y[j] * A
    vmovupd (%r11,%rax,8), %ymm5        # x[i:i+3]
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rax,8)        # store x

    # Second vector (offset 32)
    vmovupd 32(%r14,%rax,8), %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd 32(%r11,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, 32(%r11,%rax,8)

    # Third vector (offset 64)
    vmovupd 64(%r14,%rax,8), %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd 64(%r11,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, 64(%r11,%rax,8)

    # Fourth vector (offset 96)
    vmovupd 96(%r14,%rax,8), %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd 96(%r11,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, 96(%r11,%rax,8)

    addq    $128, %rax
    jmp     .step2_i_vec_unrolled

.p2align 4
.step2_i_vec_remainder:
    cmpq    %rdi, %rax
    jge     .step2_i_scalar
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd (%r11,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rax,8)
    addq    $32, %rax
    jmp     .step2_i_vec_remainder

.p2align 4
.step2_i_scalar:
    cmpq    %r15, %rax
    jge     .step2_j_next
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vmovsd  (%r11,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%rax,8)
    incq    %rax
    jmp     .step2_i_scalar

.p2align 4
.step2_j_next:
    incq    %rbx
    addq    %rbp, %r14                  # row_ptr += stride
    cmpq    %r15, %rbx
    jl      .step2_j_loop

    # ============================================================
    # Step 3: x[i] += z[i]
    # ============================================================
    xorq    %rax, %rax
    testq   %rdi, %rdi
    jz      .step3_scalar

    # Unrolled limit
    movq    %rdi, %rsi
    subq    $128, %rsi

.p2align 4
.step3_vec_unrolled:
    cmpq    %rsi, %rax
    jg      .step3_vec_remainder

    vmovupd (%r11,%rax,8), %ymm0
    vmovupd (%r13,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)

    vmovupd 32(%r11,%rax,8), %ymm0
    vmovupd 32(%r13,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, 32(%r11,%rax,8)

    vmovupd 64(%r11,%rax,8), %ymm0
    vmovupd 64(%r13,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, 64(%r11,%rax,8)

    vmovupd 96(%r11,%rax,8), %ymm0
    vmovupd 96(%r13,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, 96(%r11,%rax,8)

    addq    $128, %rax
    jmp     .step3_vec_unrolled

.p2align 4
.step3_vec_remainder:
    cmpq    %rdi, %rax
    jge     .step3_scalar
    vmovupd (%r11,%rax,8), %ymm0
    vmovupd (%r13,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    addq    $32, %rax
    jmp     .step3_vec_remainder

.p2align 4
.step3_scalar:
    cmpq    %r15, %rax
    jge     .step3_done
    vmovsd  (%r11,%rax,8), %xmm0
    vmovsd  (%r13,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    incq    %rax
    jmp     .step3_scalar

.p2align 4
.step3_done:

    # ============================================================
    # Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # ============================================================
    movq    %rsi, %r14                  # row_ptr = A (for i=0)
    xorq    %rbx, %rbx                  # i = 0

.p2align 4
.step4_i_loop:
    # Four accumulators for unrolled dot product
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rax, %rax                  # j_byte = 0
    testq   %rdi, %rdi
    jz      .step4_j_scalar

    # Unrolled limit
    movq    %rdi, %rsi
    subq    $128, %rsi

.p2align 4
.step4_j_vec_unrolled:
    cmpq    %rsi, %rax
    jg      .step4_j_vec_remainder

    # First vector (offset 0) -> accumulate into ymm0
    vmovupd (%r14,%rax,8), %ymm4
    vmovupd (%r11,%rax,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    # Second vector (offset 32) -> accumulate into ymm1
    vmovupd 32(%r14,%rax,8), %ymm4
    vmovupd 32(%r11,%rax,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    # Third vector (offset 64) -> accumulate into ymm2
    vmovupd 64(%r14,%rax,8), %ymm4
    vmovupd 64(%r11,%rax,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    # Fourth vector (offset 96) -> accumulate into ymm3
    vmovupd 96(%r14,%rax,8), %ymm4
    vmovupd 96(%r11,%rax,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $128, %rax
    jmp     .step4_j_vec_unrolled

.p2align 4
.step4_j_vec_remainder:
    cmpq    %rdi, %rax
    jge     .step4_j_scalar
    vmovupd (%r14,%rax,8), %ymm4
    vmovupd (%r11,%rax,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rax
    jmp     .step4_j_vec_remainder

.p2align 4
.step4_j_scalar:
    cmpq    %r15, %rax
    jge     .step4_accum_done
    vmovsd  (%r14,%rax,8), %xmm4
    vmovsd  (%r11,%rax,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %rax
    jmp     .step4_j_scalar

.p2align 4
.step4_accum_done:
    # Sum the four accumulators
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0

    # Horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0         # xmm0[0] = sum of 4 lanes

    # Multiply by alpha
    vmulsd  %xmm6, %xmm0, %xmm0

    # w[i] += alpha * sum
    vmovsd  (%r10,%rbx,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%rbx,8)

    # Next i
    incq    %rbx
    addq    %rbp, %r14                  # row_ptr += stride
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
