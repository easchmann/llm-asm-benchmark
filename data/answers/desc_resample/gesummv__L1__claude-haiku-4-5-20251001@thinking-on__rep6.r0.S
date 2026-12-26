.globl gesummv
.type gesummv, @function
gesummv:
    # Arguments (System V x86-64 calling convention):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8 = x
    # r9 = y
    
    push %rbx
    push %r12
    sub $24, %rsp
    
    # Save alpha and beta on stack
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    
    # Handle n <= 0
    test %rdi, %rdi
    jz .gesummv_done
    
    xor %rax, %rax              # i = 0
    
.gesummv_row_loop:
    cmp %rax, %rdi
    jge .gesummv_final_phase
    
    # Compute row index: r10 = i * n
    mov %rax, %r10
    imul %rdi, %r10
    
    # Initialize accumulators for this row
    xorpd %xmm2, %xmm2         # sum for tmp (A*x)
    xorpd %xmm3, %xmm3         # sum for y (B*x)
    
    xor %r11, %r11              # j = 0
    
    # Calculate how many pairs we can process
    mov %rdi, %r12
    sub $1, %r12                # r12 = n-1
    
.gesummv_vec_loop:
    cmp %r11, %r12
    jl .gesummv_scalar_loop
    
    # Compute index for A[i][j..j+1]
    mov %r10, %r13
    add %r11, %r13              # r13 = i*n + j
    
    # Load 2 elements from row i of A, B and 2 elements from x
    movupd (%rsi, %r13, 8), %xmm4   # [A[i][j], A[i][j+1]]
    movupd (%rdx, %r13, 8), %xmm5   # [B[i][j], B[i][j+1]]
    movupd (%r8, %r11, 8), %xmm6    # [x[j], x[j+1]]
    
    # Multiply element-wise
    mulpd %xmm6, %xmm4              # [A[i][j]*x[j], A[i][j+1]*x[j+1]]
    mulpd %xmm6, %xmm5              # [B[i][j]*x[j], B[i][j+1]*x[j+1]]
    
    # Horizontal add to get sum of the 2 products
    haddpd %xmm4, %xmm4            # [sum, sum]
    haddpd %xmm5, %xmm5
    
    # Add to main accumulator
    addsd %xmm4, %xmm2
    addsd %xmm5, %xmm3
    
    add $2, %r11
    jmp .gesummv_vec_loop
    
.gesummv_scalar_loop:
    cmp %r11, %rdi
    jge .gesummv_col_done
    
    # Compute index
    mov %r10, %r12
    add %r11, %r12              # r12 = i*n + j
    
    # Load remaining single elements
    movsd (%rsi, %r12, 8), %xmm4   # A[i][j]
    movsd (%rdx, %r12, 8), %xmm5   # B[i][j]
    movsd (%r8, %r11, 8), %xmm6    # x[j]
    
    # Multiply and accumulate
    mulsd %xmm6, %xmm4
    mulsd %xmm6, %xmm5
    addsd %xmm4, %xmm2
    addsd %xmm5, %xmm3
    
    inc %r11
    jmp .gesummv_scalar_loop
    
.gesummv_col_done:
    # Store tmp[i] and y[i]
    movsd %xmm2, (%rcx, %rax, 8)
    movsd %xmm3, (%r9, %rax, 8)
    
    inc %rax
    jmp .gesummv_row_loop
    
.gesummv_final_phase:
    # Compute y[i] = alpha * tmp[i] + beta * y[i]
    xor %rax, %rax              # i = 0
    
.gesummv_final_loop:
    cmp %rax, %rdi
    jge .gesummv_done
    
    # Load tmp[i] and y[i]
    movsd (%rcx, %rax, 8), %xmm2   # tmp[i]
    movsd (%r9, %rax, 8), %xmm3    # y[i]
    
    # Load alpha and beta
    movsd 0(%rsp), %xmm4           # alpha
    movsd 8(%rsp), %xmm5           # beta
    
    # Compute alpha * tmp[i] + beta * y[i]
    mulsd %xmm4, %xmm2             # alpha * tmp[i]
    mulsd %xmm5, %xmm3             # beta * y[i]
    addsd %xmm3, %xmm2             # sum
    
    # Store result in y[i]
    movsd %xmm2, (%r9, %rax, 8)
    
    inc %rax
    jmp .gesummv_final_loop
    
.gesummv_done:
    add $24, %rsp
    pop %r12
    pop %rbx
    ret
