    .section .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # System V calling convention:
    # %rdi = n
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rsi = A
    # %rdx = B
    # %rcx = tmp
    # %r8 = x
    # %r9 = y

    # Save callee-saved registers
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Save alpha and beta to stack (we need to preserve them)
    sub    $32, %rsp
    movsd  %xmm0, 16(%rsp)     # alpha
    movsd  %xmm1, 8(%rsp)      # beta

    # Load parameters into callee-saved registers
    mov    %rdi, %r14          # n
    mov    %rsi, %r12          # A
    mov    %rdx, %r13          # B
    mov    %rcx, %rbx          # tmp
    mov    %r8,  %r15          # x
    mov    %r9,  %rax          # y

    # Loop counter for rows
    xor    %r11, %r11          # i = 0

.Lrow_loop:
    cmp    %r14, %r11
    jge    .Lrow_end

    # Compute row offset: i * n
    mov    %r11, %rcx
    imul   %r14, %rcx          # rcx = i * n (element offset)

    # Row pointers
    lea    (%r12,%rcx,8), %rsi    # A_row = &A[i*n]
    lea    (%r13,%rcx,8), %rdx    # B_row = &B[i*n]

    # Initialize accumulators for dot products
    vxorpd %xmm0, %xmm0, %xmm0    # acc_a = 0
    vxorpd %xmm1, %xmm1, %xmm1    # acc_b = 0

    # Inner loop over columns j
    mov    %r14, %rcx            # j = n
    mov    %r15, %r8             # x_ptr = x

.Ldot_loop:
    cmp    $2, %rcx
    jl     .Ldot_tail

    # Process 2 doubles at a time (SSE2)
    vmovupd (%rsi), %xmm2        # A_row[0..1]
    vmovupd (%rdx), %xmm3        # B_row[0..1]
    vmovupd (%r8),  %xmm4        # x[0..1]

    # A contribution: xmm0 += A * x
    vmulpd %xmm2, %xmm4, %xmm2   # xmm2 = A_row * x
    vaddpd %xmm0, %xmm2, %xmm0   # xmm0 += xmm2

    # B contribution: xmm1 += B * x
    vmulpd %xmm3, %xmm4, %xmm3   # xmm3 = B_row * x
    vaddpd %xmm1, %xmm3, %xmm1   # xmm1 += xmm3

    # Advance pointers
    add    $16, %rsi             # 2 doubles = 16 bytes
    add    $16, %rdx
    add    $16, %r8
    sub    $2, %rcx
    jmp    .Ldot_loop

.Ldot_tail:
    test   %rcx, %rcx
    je     .Ldot_done

    # Process 1 remaining element
    vmovsd (%rsi), %xmm2
    vmovsd (%rdx), %xmm3
    vmovsd (%r8),  %xmm4

    vmulpd %xmm2, %xmm4, %xmm2
    vaddpd %xmm0, %xmm2, %xmm0

    vmulpd %xmm3, %xmm4, %xmm3
    vaddpd %xmm1, %xmm3, %xmm1

    add    $8, %rsi
    add    $8, %rdx
    add    $8, %r8
    dec    %rcx
    jmp    .Ldot_tail

.Ldot_done:
    # Reduce xmm0 = [a0, a1] to scalar sum
    # movhlps xmm2, xmm0: xmm2[0:63] = xmm0[64:127] = a1
    #                   xmm2[64:127] = xmm0[0:63] = a0
    # So xmm2 = [a1, a0]
    # vaddpd xmm0, xmm2: xmm2 = [a0+a1, a1+a0]
    movhlps %xmm0, %xmm2
    vaddpd  %xmm0, %xmm2, %xmm2
    # xmm2[0:63] = a0 + a1
    vmovsd %xmm2, (%rsp)          # store tmp[i] at rsp[0:8]

    # Reduce xmm1 = [b0, b1] to scalar sum
    movhlps %xmm1, %xmm3
    vaddpd  %xmm1, %xmm3, %xmm3
    # xmm3[0:63] = b0 + b1
    # Store to rsp[8:16] for temporary
    vmovsd %xmm3, 8(%rsp)

    # Compute y[i] = alpha * tmp[i] + beta * (B dot x)
    # tmp[i] is at (%rsp), B_dot_x is at 8(%rsp)
    vmovsd (%rsp), %xmm2          # tmp[i]
    vmovsd 8(%rsp), %xmm3         # B_dot_x

    # Load alpha and beta
    vmovsd 16(%rsp), %xmm4        # alpha (saved earlier)
    vmovsd 8(%rsp), %xmm5         # beta

    # alpha * tmp[i]
    vmulpd %xmm2, %xmm4, %xmm4    # xmm4 = alpha * tmp[i]
    # beta * B_dot_x
    vmulpd %xmm3, %xmm5, %xmm5    # xmm5 = beta * B_dot_x

    # Sum: alpha*tmp + beta*B_dot_x
    vaddpd %xmm4, %xmm5, %xmm4    # xmm4 = alpha*tmp[i] + beta*B_dot_x

    # Store to y[i]
    mov    %r11, %rcx
    imul   $8, %rcx
    vmovsd %xmm4, (%rax,%rcx)

    # Also store tmp[i] to the actual tmp array
    mov    %r11, %rcx
    imul   $8, %rcx
    vmovsd %xmm2, (%rbx,%rcx)

    inc    %r11
    jmp    .Lrow_loop

.Lrow_end:
    vzeroupper
    add    $32, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size gesummv, .-gesummv
