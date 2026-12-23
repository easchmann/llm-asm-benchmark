.globl bicg
.type bicg, @function

bicg:
    # Arguments (System V AMD64 ABI):
    # rdi = m
    # rsi = n
    # rdx = A (pointer to matrix)
    # rcx = s (pointer to output vector, m elements)
    # r8 = q (pointer to output vector, n elements)
    # r9 = p (pointer to input vector, m elements)
    # [rsp+8] = r (pointer to input vector, n elements)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    
    # Load r pointer from stack
    mov 16(%rbp), %r10
    
    # Initialize s to zeros
    xor %r11, %r11
    xor %rax, %rax
    
init_loop:
    cmp %rdi, %r11
    jge init_done
    movq %rax, (%rcx, %r11, 8)
    inc %r11
    jmp init_loop
    
init_done:
    
    # Outer loop: for each row i of A
    xor %r12, %r12  # r12 = i
    
row_loop:
    cmp %rsi, %r12
    jge row_loop_done
    
    # Calculate byte offset to start of row i: i*m*8
    mov %r12, %r13
    imul %rdi, %r13
    shl $3, %r13
    
    # Calculate pointer to row i: r14 = A + i*m*8
    lea (%rdx, %r13, 1), %r14
    
    # Compute q[i] = sum of A[i][j] * p[j] for j=0..m-1
    vpxor %xmm0, %xmm0, %xmm0  # xmm0 = 0.0
    xor %rbx, %rbx  # rbx = j
    
dot_product_loop:
    cmp %rdi, %rbx
    jge dot_product_done
    
    vmovsd (%r14, %rbx, 8), %xmm1    # xmm1 = A[i][j]
    vmulsd (%r9, %rbx, 8), %xmm1, %xmm1  # xmm1 *= p[j]
    vaddsd %xmm1, %xmm0, %xmm0      # xmm0 += xmm1
    
    inc %rbx
    jmp dot_product_loop
    
dot_product_done:
    vmovsd %xmm0, (%r8, %r12, 8)  # q[i] = xmm0
    
    # Update s: for each j, s[j] += r[i] * A[i][j]
    vmovsd (%r10, %r12, 8), %xmm2  # xmm2 = r[i]
    xor %rbx, %rbx  # rbx = j
    
s_update_loop:
    cmp %rdi, %rbx
    jge s_update_done
    
    vmovsd (%rcx, %rbx, 8), %xmm3       # xmm3 = s[j]
    vmovsd (%r14, %rbx, 8), %xmm4      # xmm4 = A[i][j]
    vmulsd %xmm2, %xmm4, %xmm4         # xmm4 *= r[i]
    vaddsd %xmm4, %xmm3, %xmm3         # xmm3 += xmm4
    vmovsd %xmm3, (%rcx, %rbx, 8)      # s[j] = xmm3
    
    inc %rbx
    jmp s_update_loop
    
s_update_done:
    
    inc %r12
    jmp row_loop
    
row_loop_done:
    
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
