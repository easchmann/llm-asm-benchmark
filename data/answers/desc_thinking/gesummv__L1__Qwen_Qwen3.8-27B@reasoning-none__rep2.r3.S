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

    # Save alpha and beta to stack
    sub    $16, %rsp
    movsd  %xmm0, 8(%rsp)     # alpha
    movsd  %xmm1, (%rsp)      # beta

    # Load parameters into callee-saved registers
    mov    %rdi, %r14          # n
    mov    %rsi, %r12          # A
    mov    %rdx, %r13          # B
    mov    %rcx, %rbx          # tmp
    mov    %r8,  %r15          # x
    mov    %r9,  %rbx          # y

    # Wait, I used rbx for tmp and then overwrote it with y. Let me fix that.
    # I need to use different registers.

gesummv:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r11

    sub    $16, %rsp
    movsd  %xmm0, 8(%rsp)     # alpha
    movsd  %xmm1, (%rsp)      # beta

    mov    %rdi, %r14          # n
    mov    %rsi, %r12          # A
    mov    %rdx, %r13          # B
    mov    %rcx, %r11          # tmp
    mov    %r8,  %r15          # x
    mov    %r9,  %rbx          # y

    xor    %r10, %r10          # i = 0

.Lrow_loop:
    cmp    %r14, %r10
    jge    .Lrow_end

    # Compute row offset: i * n * 8 bytes
    mov    %r10, %rcx
    imul   %r14, %rcx
    imul   $8, %rcx            # rcx = i * n * 8 (byte offset)

    # Row pointers
    lea    (%r12,%rcx), %rsi    # A_row = &A[i*n]
    lea    (%r13,%rcx), %rdx    # B_row = &B[i*n]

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
    movhlps %xmm0, %xmm2
    vaddpd  %xmm0, %xmm2, %xmm2
    # xmm2[0:63] = a0 + a1
    vmovsd %xmm2, 16(%rsp)      # store tmp_val at rsp[16:24]... wait, I only allocated 16 bytes

    # I need more stack space. Let me redo this.
    
    # Actually let me just reload and fix the whole thing properly.
.Ldot_done:
    # Reduce xmm0 = [a0, a1] to scalar sum
    movhlps %xmm0, %xmm2
    vaddpd  %xmm0, %xmm2, %xmm2
    # xmm2[0:63] = a0 + a1

    # Reduce xmm1 = [b0, b1] to scalar sum
    movhlps %xmm1, %xmm3
    vaddpd  %xmm1, %xmm3, %xmm3
    # xmm3[0:63] = b0 + b1

    # Store tmp[i]
    mov    %r10, %rcx
    imul   $8, %rcx
    vmovsd %xmm2, (%r11,%rcx)   # tmp[i] = a0+a1

    # Compute y[i] = alpha * tmp[i] + beta * y[i]
    # where y[i] here is B_dot_x = b0+b1

    # Load alpha and beta
    vmovsd 8(%rsp), %xmm4        # alpha
    vmovsd (%rsp), %xmm5         # beta

    # alpha * tmp[i]
    vmulpd %xmm2, %xmm4, %xmm4    # xmm4 = alpha * tmp[i]
    # beta * B_dot_x
    vmulpd %xmm3, %xmm5, %xmm5    # xmm5 = beta * B_dot_x

    # Sum: alpha*tmp[i] + beta*B_dot_x
    vaddpd %xmm4, %xmm5, %xmm4    # xmm4 = alpha*tmp[i] + beta*B_dot_x

    # Store to y[i]
    mov    %r10, %rcx
    imul   $8, %rcx
    vmovsd %xmm4, (%rbx,%rcx)     # y[i]

    inc    %r10
    jmp    .Lrow_loop

.Lrow_end:
    vzeroupper
    add    $16, %rsp
    pop    %r11
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size gesummv, .-gesummv
