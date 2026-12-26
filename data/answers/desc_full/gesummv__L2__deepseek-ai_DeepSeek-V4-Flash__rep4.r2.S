.globl gesummv
.type gesummv, @function

.text
gesummv:
    # Arguments:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y

    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Save vector registers that must be preserved
    sub    $0x80, %rsp
    vmovdqu %ymm6, 0x0(%rsp)
    vmovdqu %ymm7, 0x20(%rsp)
    vmovdqu %ymm8, 0x40(%rsp)
    vmovdqu %ymm9, 0x60(%rsp)

    # Save alpha and beta
    vmovsd %xmm0, -8(%rsp)
    vmovsd %xmm1, -16(%rsp)

    mov    %rdi, %r10       # n
    test   %rdi, %rdi
    jle    .Ldone

    # Step 1: compute tmp = A * x
    xor    %r11, %r11       # row index i
.Lrow_loop:
    # compute base for A row: A + i*n*8
    mov    %r11, %rax
    imul   %r10, %rax
    shl    $3, %rax
    lea    (%rsi,%rax), %r12   # ptr to A[i][0]

    vxorpd %ymm0, %ymm0, %ymm0   # accumulator (4 doubles)
    vxorpd %xmm3, %xmm3, %xmm3   # scalar accumulator
    
    xor    %r13, %r13       # column index j
    mov    %r10, %rbx       # remaining columns
    # Process 4 columns at a time
.Lcol_loop:
    cmp    $4, %rbx
    jl     .Lcol_scalar

    vmovupd (%r12), %ymm1
    vmovupd (%r8,%r13,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    add    $4, %r13
    add    $32, %r12
    sub    $4, %rbx
    jmp    .Lcol_loop

.Lcol_scalar:
    test   %rbx, %rbx
    jz     .Lrow_done
    
    # Handle remaining elements with scalar
    vmovsd 0(%r12), %xmm1
    vmovsd (%r8,%r13,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm3   # scalar accumulator in xmm3
    
    inc    %r13
    add    $8, %r12
    dec    %rbx
    jmp    .Lcol_scalar

.Lrow_done:
    # Sum the vector accumulator
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddsd  %xmm0, %xmm1, %xmm0
    
    # Add scalar remainder
    vaddsd  %xmm3, %xmm0, %xmm0
    
    # Store tmp[i]
    vmovsd  %xmm0, (%rcx,%r11,8)
    
    inc    %r11
    cmp    %r10, %r11
    jl     .Lrow_loop

    # Step 2: compute y = alpha * (A*x)  + beta * (B*x)
    # We can compute B*x and combine in one pass
    xor    %r11, %r11       # row index i
.Ly_loop:
    # Compute B*x dot product
    mov    %r11, %rax
    imul   %r10, %rax
    shl    $3, %rax
    lea    (%rdx,%rax), %r12   # ptr to B[i][0]

    vxorpd %ymm0, %ymm0, %ymm0   # accumulator for B*x
    vxorpd %xmm3, %xmm3, %xmm3   # scalar accumulator
    xor    %r13, %r13
    mov    %r10, %rbx

.LB_col_loop:
    cmp    $4, %rbx
    jl     .LB_col_scalar

    vmovupd (%r12), %ymm1
    vmovupd (%r8,%r13,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    add    $4, %r13
    add    $32, %r12
    sub    $4, %rbx
    jmp    .LB_col_loop

.LB_col_scalar:
    test   %rbx, %rbx
    jz     .LB_row_done
    
    vmovsd 0(%r12), %xmm1
    vmovsd (%r8,%r13,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm3
    
    inc    %r13
    add    $8, %r12
    dec    %rbx
    jmp    .LB_col_scalar

.LB_row_done:
    # Sum vector accumulator for B*x
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddsd  %xmm0, %xmm1, %xmm0
    
    # Add scalar remainder
    vaddsd  %xmm3, %xmm0, %xmm0   # xmm0 now = (B*x)[i]
    
    # Load tmp[i] which is (A*x)[i]
    vmovsd  (%rcx,%r11,8), %xmm1
    
    # y[i] = alpha * tmp[i] + beta * (B*x)[i]
    vmulsd  -8(%rsp), %xmm1, %xmm1   # alpha * tmp[i]
    vmulsd  -16(%rsp), %xmm0, %xmm0  # beta * (B*x)[i]
    vaddsd  %xmm1, %xmm0, %xmm0
    
    vmovsd  %xmm0, (%r9,%r11,8)
    
    inc    %r11
    cmp    %r10, %r11
    jl     .Ly_loop

.Ldone:
    # restore vector regs
    vmovdqu 0x0(%rsp), %ymm6
    vmovdqu 0x20(%rsp), %ymm7
    vmovdqu 0x40(%rsp), %ymm8
    vmovdqu 0x60(%rsp), %ymm9
    add    $0x80, %rsp

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    leave
    ret
.size gesummv, .-gesummv
