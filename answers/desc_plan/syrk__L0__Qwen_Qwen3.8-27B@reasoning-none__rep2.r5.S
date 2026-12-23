.text
.globl syrk
.type syrk, @function

syrk:
    # System V calling convention:
    # %rdi = n
    # %rsi = m
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rdx = C
    # %rcx = A

    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Store constants in callee-saved registers
    movq    %rdi, %r12    # r12 = n
    movq    %rsi, %r13    # r13 = m
    movq    %rdx, %r14    # r14 = C base
    movq    %rcx, %r15    # r15 = A base

    # alpha in %xmm0, beta in %xmm1
    # We'll use %xmm2 for dot product accumulator
    # %xmm3, %xmm4 for loading A values
    # %xmm5 for temporary

    # Pre-compute stride factors
    # C row stride = n * 8 bytes
    # A row stride = m * 8 bytes
    movq    %r12, %rax
    shlq    $3, %rax      # rax = n * 8 (C row stride in bytes)
    movq    %rax, %r11    # r11 = C row stride
    movq    %r13, %rax
    shlq    $3, %rax      # rax = m * 8 (A row stride in bytes)
    movq    %rax, %r10    # r10 = A row stride

    # Outer loop: i from 0 to n-1
    xorq    %rdi, %rdi    # i = 0

.Louter:
    # Compute C row pointer: r14 + i * C_row_stride
    # Compute A row pointer for row i: r15 + i * A_row_stride
    movq    %rdi, %rax
    imulq   %r11, %rax    # rax = i * C_row_stride
    addq    %r14, %rax    # rax = &C[i][0]

    movq    %rdi, %rbx
    imulq   %r10, %rbx    # rbx = i * A_row_stride
    addq    %r15, %rbx    # rbx = &A[i][0]

    # Step 1: C[i][j] *= beta for j = 0..i
    # We can do this in a simple loop
    movq    %rdi, %rcx    # rcx = j counter, starts at 0
.Lbeta_loop:
    cmpq    %rdi, %rcx
    jg      .Lbeta_done
    vmulsd  %xmm1, (%rax,%rcx,8), %xmm2
    vmovsd  %xmm2, (%rax,%rcx,8)
    incq    %rcx
    jmp     .Lbeta_loop
.Lbeta_done:

    # Step 2: For each j from 0 to i, compute dot product and accumulate
    xorq    %rsi, %rsi    # j = 0
.Lj_loop:
    cmpq    %rdi, %rsi
    jg      .Lnext_i

    # Compute A row pointer for row j: r15 + j * A_row_stride
    movq    %rsi, %rax
    imulq   %r10, %rax    # rax = j * A_row_stride
    addq    %r15, %rax    # rax = &A[j][0]

    # Now rax = &A[j][0], rbx = &A[i][0]
    # Compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    xorpd   %xmm2, %xmm2  # dot = 0.0

    # Vectorize over k: process 2 doubles at a time with SSE
    # Or just do scalar for simplicity, since m is runtime
    xorq    %rdx, %rdx    # k = 0
.Lk_loop:
    cmpq    %r13, %rdx
    jge     .Lk_done
    vmulsd  (%rbx,%rdx,8), (%rax,%rdx,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm2
    incq    %rdx
    jmp     .Lk_loop
.Lk_done:

    # C[i*n + j] += alpha * dot
    # &C[i][j] = r14 + i * C_row_stride + j * 8
    # We already have rax = &C[i][0] from above, but let's recompute or reuse
    # Actually, we overwrote rax. Let's recompute:
    movq    %rdi, %r8
    imulq   %r11, %r8     # r8 = i * C_row_stride
    addq    %r14, %r8     # r8 = &C[i][0]

    # Now add alpha * dot to C[i][j]
    vmulsd  %xmm0, %xmm2, %xmm2   # xmm2 = alpha * dot
    vaddsd  (%r8,%rsi,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rsi,8)

    incq    %rsi
    jmp     .Lj_loop

.Lnext_i:
    incq    %rdi
    cmpq    %r12, %rdi
    jl      .Louter

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
