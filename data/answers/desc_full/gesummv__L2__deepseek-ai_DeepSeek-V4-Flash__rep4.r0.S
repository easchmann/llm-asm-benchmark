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
    sub    $0x100, %rsp
    vmovdqu %ymm6, 0x0(%rsp)
    vmovdqu %ymm7, 0x20(%rsp)
    vmovdqu %ymm8, 0x40(%rsp)
    vmovdqu %ymm9, 0x60(%rsp)
    vmovdqu %ymm10, 0x80(%rsp)
    vmovdqu %ymm11, 0xa0(%rsp)
    vmovdqu %ymm12, 0xc0(%rsp)
    vmovdqu %ymm13, 0xe0(%rsp)
    
    # Save alpha and beta
    vmovapd %xmm0, %xmm14
    vmovapd %xmm1, %xmm15

    mov    %rdi, %r10       # n
    test   %rdi, %rdi
    jle    .Ldone

    # Precompute n as double and 4*n, 8*n for strides
    cvtsi2sd %r10d, %xmm2
    # We'll compute n*8 for byte offsets

    # Step 1: compute tmp = A * x
    xor    %r11, %r11       # row index i
.Lrow_loop:
    # compute base for A row: A + i*n*8
    mov    %r11, %rax
    imul   %r10, %rax
    shl    $3, %rax
    lea    (%rsi,%rax), %r12   # ptr to A[i][0]

    # zero accumulator for dot product
    vxorpd %ymm0, %ymm0, %ymm0
    
    xor    %r13, %r13       # column index j
    mov    %r10, %rbx       # remaining columns
    # We'll process 4 columns at a time if possible
.Lcol_loop:
    cmp    $4, %rbx
    jl     .Lcol_scalar

    # Load 4 elements from A row
    vmovupd (%r12), %ymm1
    # Load 4 x values
    vmovupd (%r8,%r13,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    add    $4, %r13
    add    $32, %r12
    sub    $4, %rbx
    jmp    .Lcol_loop

.Lcol_scalar:
    test   %rbx, %rbx
    jz     .Lrow_done
    # scalar fallback
    vmovsd 0(%r12), %xmm1
    vmovsd (%r8,%r13,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    inc    %r13
    add    $8, %r12
    dec    %rbx
    jmp    .Lcol_scalar

.Lrow_done:
    # tmp[i] = sum
    vmovsd %xmm0, (%rcx,%r11,8)
    inc    %r11
    cmp    %r10, %r11
    jl     .Lrow_loop

    # Step 2: compute y = alpha * tmp + beta * (B * x)
    # We'll accumulate in y directly.
    xor    %r11, %r11       # row index i
.Ly_loop:
    # First, compute beta * (B*x) into a temp register
    mov    %r11, %rax
    imul   %r10, %rax
    shl    $3, %rax
    lea    (%rdx,%rax), %r12   # ptr to B[i][0]

    vxorpd %ymm1, %ymm1, %ymm1   # sum for B*x
    xor    %r13, %r13
    mov    %r10, %rbx

.LB_col_loop:
    cmp    $4, %rbx
    jl     .LB_col_scalar

    vmovupd (%r12), %ymm2
    vmovupd (%r8,%r13,8), %ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm1

    add    $4, %r13
    add    $32, %r12
    sub    $4, %rbx
    jmp    .LB_col_loop

.LB_col_scalar:
    test   %rbx, %rbx
    jz     .LB_row_done
    vmovsd 0(%r12), %xmm2
    vmovsd (%r8,%r13,8), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm1
    inc    %r13
    add    $8, %r12
    dec    %rbx
    jmp    .LB_col_scalar

.LB_row_done:
    # Now compute: y[i] = alpha * tmp[i] + beta * (B*x)[i]
    vmovsd (%rcx,%r11,8), %xmm2
    vmulpd  %xmm14, %xmm2, %xmm2    # alpha * tmp[i]
    vmulpd  %xmm15, %xmm1, %xmm1    # beta * (B*x)[i]
    vaddpd  %xmm2, %xmm1, %xmm0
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
    vmovdqu 0x80(%rsp), %ymm10
    vmovdqu 0xa0(%rsp), %ymm11
    vmovdqu 0xc0(%rsp), %ymm12
    vmovdqu 0xe0(%rsp), %ymm13
    add    $0x100, %rsp

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    leave
    ret
.size gesummv, .-gesummv
