.section .text
.global gesummv
.type gesummv, @function

gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment:
    # %rdi = n
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rsi = A
    # %rdx = B
    # %rcx = tmp
    # %r8  = x
    # %r9  = y

    movq    %rdi, %r13        # n
    movq    %rcx, %r12        # tmp
    movq    %r8, %r14         # x
    movq    %r9, %r15         # y

    # Broadcast alpha and beta to full YMM registers
    vbroadcastsd %xmm0, %ymm2  # alpha
    vbroadcastsd %xmm1, %ymm3  # beta

    # Zero tmp array (length n)
    movq    %r13, %rdi        # n
    movq    %r12, %rsi        # tmp
    shrq    $1, %rdi          # n/2
    testq   %rdi, %rdi
    je      1f
    vxorpd  %ymm0, %ymm0, %ymm0
1:  vmovapd %ymm0, (%rsi)
    addq    $32, %rsi
    decq    %rdi
    jne     1b

    # Handle odd element if n is odd
    testb   $1, %r13b
    je      2f
    vmovsd  %xmm0, (%rsi)
2:

    # Compute tmp = A * x
    # Outer loop over rows i = 0..n-1
    movq    $0, %rdi          # i = 0
    movq    %rsi, %r10        # save A base
    movq    %r14, %r11        # x base

.outer_loop_A:
    # Load row i of A
    movq    %rdi, %rax
    imulq   %r13, %rax        # i * n
    leaq    (%r10,%rax,8), %r8 # A + i*n

    # Initialize accumulator for this row
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm4, %ymm4, %ymm4

    # Inner loop over j (vectorized by 4)
    movq    %r13, %rcx        # n
    shrq    $2, %rcx          # n/4
    testq   %rcx, %rcx
    je      .A_scalar_loop

.A_vector_loop:
    vmovapd (%r8), %ymm5      # load 4 elements of A
    vmovapd (%r11), %ymm6     # load 4 elements of x
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm4, %ymm4  # duplicate for horizontal sum later
    addq    $32, %r8
    addq    $32, %r11
    decq    %rcx
    jne     .A_vector_loop

    # Horizontal sum of ymm1 (4 elements)
    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

.A_scalar_loop:
    # Handle remainder elements (n % 4)
    movq    %r13, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    je      .A_store
    movq    %r8, %r9
    movq    %r11, %r8
.A_scalar:
    vmovsd  (%r9), %xmm5
    vmovsd  (%r8), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    addq    $8, %r9
    addq    $8, %r8
    decq    %rcx
    jne     .A_scalar

.A_store:
    vmovsd  %xmm1, (%r12,%rdi,8)  # tmp[i] = dot product

    # Restore x pointer for next row
    movq    %r14, %r11

    incq    %rdi
    cmpq    %r13, %rdi
    jne     .outer_loop_A

    # Compute tmp = alpha * tmp (scale tmp by alpha)
    movq    %r13, %rcx
    shrq    $1, %rcx
    testq   %rcx, %rcx
    je      .alpha_scalar
    movq    %r12, %rdi
.alpha_vector:
    vmovapd (%rdi), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vmovapd %ymm1, (%rdi)
    addq    $32, %rdi
    decq    %rcx
    jne     .alpha_vector

.alpha_scalar:
    testb   $1, %r13b
    je      .compute_Bx
    vmovsd  (%rdi), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)

.compute_Bx:
    # Compute y = beta * B * x directly into y
    movq    $0, %rdi          # i = 0
    movq    %rdx, %r10        # B base

.outer_loop_B:
    movq    %rdi, %rax
    imulq   %r13, %rax        # i * n
    leaq    (%r10,%rax,8), %r8 # B + i*n

    vxorpd  %ymm1, %ymm1, %ymm1

    movq    %r13, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    je      .B_scalar_loop

.B_vector_loop:
    vmovapd (%r8), %ymm5
    vmovapd (%r14), %ymm6
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $32, %r8
    decq    %rcx
    jne     .B_vector_loop

    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

.B_scalar_loop:
    movq    %r13, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    je      .B_scale_store
    movq    %r8, %r9
.B_scalar:
    vmovsd  (%r9), %xmm5
    vmovsd  (%r14,%rcx,8), %xmm6  # x[j]
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    addq    $8, %r9
    decq    %rcx
    jne     .B_scalar

.B_scale_store:
    vmulsd  %xmm3, %xmm1, %xmm1   # multiply by beta
    vmovsd  %xmm1, (%r15,%rdi,8)  # y[i] = beta * (B*x)_i

    incq    %rdi
    cmpq    %r13, %rdi
    jne     .outer_loop_B

    # Final: y += tmp (y = alpha*A*x + beta*B*x)
    movq    %r13, %rcx
    shrq    $1, %rcx
    testq   %rcx, %rcx
    je      .add_scalar
    movq    %r12, %rsi
    movq    %r15, %rdi
.add_vector:
    vmovapd (%rsi), %ymm1
    vaddpd  (%rdi), %ymm1, %ymm1
    vmovapd %ymm1, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jne     .add_vector

.add_scalar:
    testb   $1, %r13b
    je      .done
    vmovsd  (%rsi), %xmm1
    vaddsd  (%rdi), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)

.done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
