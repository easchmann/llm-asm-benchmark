.globl gemver

gemver:
    # Parameters (System V AMD64 ABI):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # 8(rsp) = w (after return address)
    # 16(rsp) = x
    # 24(rsp) = y
    # 32(rsp) = z
    
    push %rbp
    mov %rsp, %rbp
    
    # Save alpha and beta to stack
    movsd %xmm0, -8(%rbp)          # alpha
    movsd %xmm1, -16(%rbp)         # beta
    
    # Local variables: n, A, u1, v1, u2, v2, w, x, y, z in registers/stack
    # Use caller-saved registers: rax, rcx, rdx, rsi, rdi, r10, r11
    # and save callee-saved to stack if needed
    
    mov %rdi, %r10                 # r10 = n
    mov %rsi, %r11                 # r11 = A
    
    # Step 1: A += u1 * v1^T
    xor %rax, %rax                 # i = 0
.loop1_i:
    cmp %r10, %rax
    jge .loop1_done
    
    movsd (%rdx,%rax,8), %xmm2     # u1[i]
    xor %rsi, %rsi                 # j = 0
    
.loop1_j:
    cmp %r10, %rsi
    jge .loop1_i_next
    
    mov %rax, %rdi
    imul %r10, %rdi                # i*n
    add %rsi, %rdi                 # i*n + j
    
    movsd (%rcx,%rsi,8), %xmm3     # v1[j]
    mulsd %xmm2, %xmm3
    addsd (%r11,%rdi,8), %xmm3
    movsd %xmm3, (%r11,%rdi,8)
    
    inc %rsi
    jmp .loop1_j
    
.loop1_i_next:
    inc %rax
    jmp .loop1_i
    
.loop1_done:
    # Step 2: A += u2 * v2^T
    xor %rax, %rax                 # i = 0
.loop2_i:
    cmp %r10, %rax
    jge .loop2_done
    
    movsd (%r8,%rax,8), %xmm2      # u2[i]
    xor %rsi, %rsi                 # j = 0
    
.loop2_j:
    cmp %r10, %rsi
    jge .loop2_i_next
    
    mov %rax, %rdi
    imul %r10, %rdi
    add %rsi, %rdi
    
    movsd (%r9,%rsi,8), %xmm3      # v2[j]
    mulsd %xmm2, %xmm3
    addsd (%r11,%rdi,8), %xmm3
    movsd %xmm3, (%r11,%rdi,8)
    
    inc %rsi
    jmp .loop2_j
    
.loop2_i_next:
    inc %rax
    jmp .loop2_i
    
.loop2_done:
    # Step 3: x += beta * A^T * y + z
    mov 16(%rbp), %rsi             # rsi = w
    mov 24(%rbp), %rdi             # rdi = x
    mov 32(%rbp), %rcx             # rcx = y
    mov 40(%rbp), %rdx             # rdx = z
    
    xor %rax, %rax                 # i = 0
.loop3_i:
    cmp %r10, %rax
    jge .loop3_done
    
    xorpd %xmm3, %xmm3
    xor %rbx, %rbx                 # j = 0
    
.loop3_j:
    cmp %r10, %rbx
    jge .loop3_j_done
    
    mov %rbx, %r12
    imul %r10, %r12
    add %rax, %r12
    
    movsd (%r11,%r12,8), %xmm4     # A[j*n+i]
    movsd (%rcx,%rbx,8), %xmm5     # y[j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %rbx
    jmp .loop3_j
    
.loop3_j_done:
    movsd -16(%rbp), %xmm4         # beta
    mulsd %xmm4, %xmm3
    movsd (%rdx,%rax,8), %xmm5     # z[i]
    addsd %xmm5, %xmm3
    addsd (%rdi,%rax,8), %xmm3     # x[i]
    movsd %xmm3, (%rdi,%rax,8)
    
    inc %rax
    jmp .loop3_i
    
.loop3_done:
    # Step 4: w += alpha * A * x
    mov 16(%rbp), %rsi             # rsi = w
    mov 24(%rbp), %rdi             # rdi = x
    
    xor %rax, %rax                 # i = 0
.loop4_i:
    cmp %r10, %rax
    jge .loop4_done
    
    xorpd %xmm3, %xmm3
    xor %rbx, %rbx                 # j = 0
    
.loop4_j:
    cmp %r10, %rbx
    jge .loop4_j_done
    
    mov %rax, %rcx
    imul %r10, %rcx
    add %rbx, %rcx
    
    movsd (%r11,%rcx,8), %xmm4     # A[i*n+j]
    movsd (%rdi,%rbx,8), %xmm5     # x[j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm3
    
    inc %rbx
    jmp .loop4_j
    
.loop4_j_done:
    movsd -8(%rbp), %xmm4          # alpha
    mulsd %xmm4, %xmm3
    addsd (%rsi,%rax,8), %xmm3     # w[i]
    movsd %xmm3, (%rsi,%rax,8)
    
    inc %rax
    jmp .loop4_i
    
.loop4_done:
    pop %rbp
    ret
