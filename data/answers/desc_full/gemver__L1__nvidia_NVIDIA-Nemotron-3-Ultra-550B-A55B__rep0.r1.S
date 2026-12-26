.section .text
.globl gemver
.type gemver, @function
gemver:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # Load stack arguments (w, x, y, z) after pushes
    # Original stack: return address at 0(%rsp), then w at 8, x at 16, y at 24, z at 32.
    # After 6 pushes (48 bytes), they are at 56, 64, 72, 80.
    movq    56(%rsp), %r10      # w
    movq    64(%rsp), %r11      # x
    movq    72(%rsp), %r12      # y
    movq    80(%rsp), %r13      # z

    # Register assignment for first six integer/pointer args:
    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # Move v1, v2 to callee-saved registers to free rcx, r9 for loop counters
    movq    %rcx, %r14          # r14 = v1
    movq    %r9,  %r15          # r15 = v2

    # Precompute row stride in bytes: n * 8
    movq    %rdi, %rax
    shlq    $3, %rax
    movq    %rax, %rbp          # rbp = row_stride

    # Compute n_vec = n & ~3 (largest multiple of 4 <= n)
    movq    %rdi, %r9
    andq    $-4, %r9            # r9 = n_vec

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd  %xmm0, %ymm0  # ymm0 = alpha (4 copies)
    vbroadcastsd  %xmm1, %ymm1  # ymm1 = beta  (4 copies)

    ########################################
    # Step 1: A += u1*v1^T + u2*v2^T
    ########################################
    xorq    %rbx, %rbx          # i = 0
    movq    %rsi, %rcx          # rcx = current row pointer (A + i*row_stride)

.L_step1_outer:
    # Load u1[i] and u2[i], broadcast to YMM
    vmovsd  (%rdx,%rbx,8), %xmm2
    vmovsd  (%r8,%rbx,8),  %xmm3
    vbroadcastsd  %xmm2, %ymm2  # ymm2 = u1[i]
    vbroadcastsd  %xmm3, %ymm3  # ymm3 = u2[i]

    xorq    %rax, %rax          # j = 0

.L_step1_vec:
    cmpq    %r9, %rax
    jge     .L_step1_scalar

    # Load v1[j:j+3] and v2[j:j+3]
    vmovupd (%r14,%rax,8), %ymm4
    vmovupd (%r15,%rax,8), %ymm5

    # Compute u1[i]*v1 + u2[i]*v2
    vmulpd  %ymm4, %ymm2, %ymm4
    vmulpd  %ymm5, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # Load A[i][j:j+3], add, store
    vmovupd (%rcx,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .L_step1_vec

.L_step1_scalar:
    cmpq    %rdi, %rax
    jge     .L_step1_outer_next

    movsd   (%r14,%rax,8), %xmm4
    movsd   (%r15,%rax,8), %xmm5
    mulsd   %xmm2, %xmm4
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    addsd   (%rcx,%rax,8), %xmm4
    movsd   %xmm4, (%rcx,%rax,8)
    addq    $1, %rax
    jmp     .L_step1_scalar

.L_step1_outer_next:
    addq    %rbp, %rcx          # advance to next row
    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jl      .L_step1_outer

    ########################################
    # Step 2: x += beta * A^T * y
    ########################################
    xorq    %rbx, %rbx          # j = 0 (row index)
    movq    %rsi, %rcx          # rcx = current row pointer

.L_step2_outer:
    # Load y[j], broadcast, multiply by beta
    vmovsd  (%r12,%rbx,8), %xmm2
    vbroadcastsd  %xmm2, %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2     # ymm2 = beta * y[j]

    xorq    %rax, %rax          # i = 0 (column index)

.L_step2_vec:
    cmpq    %r9, %rax
    jge     .L_step2_scalar

    # Load A[j][i:i+3]
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3     # beta * y[j] * A[j][i:i+3]

    # Load x[i:i+3], add, store
    vmovupd (%r11,%rax,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .L_step2_vec

.L_step2_scalar:
    cmpq    %rdi, %rax
    jge     .L_step2_outer_next

    movsd   (%rcx,%rax,8), %xmm3
    mulsd   %xmm2, %xmm3            # xmm2 holds beta*y[j] in low 64 bits
    addsd   (%r11,%rax,8), %xmm3
    movsd   %xmm3, (%r11,%rax,8)
    addq    $1, %rax
    jmp     .L_step2_scalar

.L_step2_outer_next:
    addq    %rbp, %rcx          # next row
    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jl      .L_step2_outer

    ########################################
    # Step 3: x += z
    ########################################
    xorq    %rax, %rax

.L_step3_vec:
    cmpq    %r9, %rax
    jge     .L_step3_scalar

    vmovupd (%r11,%rax,8), %ymm2   # x
    vmovupd (%r13,%rax,8), %ymm3   # z
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .L_step3_vec

.L_step3_scalar:
    cmpq    %rdi, %rax
    jge     .L_step3_done

    movsd   (%r11,%rax,8), %xmm2
    addsd   (%r13,%rax,8), %xmm2
    movsd   %xmm2, (%r11,%rax,8)
    addq    $1, %rax
    jmp     .L_step3_scalar

.L_step3_done:

    ########################################
    # Step 4: w += alpha * A * x
    ########################################
    xorq    %rbx, %rbx          # i = 0 (row index)
    movq    %rsi, %rcx          # rcx = current row pointer

.L_step4_outer:
    vxorpd  %ymm2, %ymm2, %ymm2   # vector accumulator = 0
    xorq    %rax, %rax          # j = 0

.L_step4_vec:
    cmpq    %r9, %rax
    jge     .L_step4_hsum

    vmovupd (%rcx,%rax,8), %ymm3   # A[i][j:j+3]
    vmovupd (%r11,%rax,8), %ymm4   # x[j:j+3]
    vmulpd  %ymm3, %ymm4, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .L_step4_vec

.L_step4_hsum:
    # Horizontal sum of ymm2 into xmm2
    vextractf128  $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2   # xmm2[0] = sum of 4 elements

    # Scalar cleanup for remaining columns, accumulating into xmm2
    cmpq    %rdi, %rax
    jge     .L_step4_scalar_done

.L_step4_scalar:
    movsd   (%rcx,%rax,8), %xmm3
    mulsd   (%r11,%rax,8), %xmm3
    addsd   %xmm3, %xmm2
    addq    $1, %rax
    cmpq    %rdi, %rax
    jl      .L_step4_scalar

.L_step4_scalar_done:
    # Multiply by alpha and add to w[i]
    vmulsd  %xmm0, %xmm2, %xmm2
    addsd   (%r10,%rbx,8), %xmm2
    movsd   %xmm2, (%r10,%rbx,8)

    # Next row
    addq    %rbp, %rcx
    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jl      .L_step4_outer

    # Epilogue: restore callee-saved registers
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
