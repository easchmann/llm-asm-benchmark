.globl gemver

gemver:
    # Arguments:
    # rdi = n
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # stack+8 = w
    # stack+16 = x
    # stack+24 = y
    # stack+32 = z

    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    
    # Save registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save xmm0 (alpha) and xmm1 (beta)
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    
    # Load pointers from stack
    mov 16(%rbp), %r10      # w
    mov 24(%rbp), %r11      # x
    mov 32(%rbp), %r12      # y
    mov 40(%rbp), %r13      # z
    
    mov %rdi, %r14          # n in r14
    mov %rsi, %r15          # A in r15
    
    # Save u2 and v2 pointers since r8, r9 may be overwritten
    mov %r8, -24(%rbp)      # u2
    mov %r9, -32(%rbp)      # v2
    
    # ============================================
    # Step 1: Update A with outer products
    # A += u1 * v1^T + u2 * v2^T
    # ============================================
    
    xor %rbx, %rbx          # i = 0
.L_outer_i:
    cmp %r14, %rbx
    jge .L_outer_done
    
    # Load u1[i] and u2[i]
    mov %rbx, %rax
    shl $3, %rax
    movsd (%rdx, %rax), %xmm2       # u1[i]
    mov -24(%rbp), %r8              # reload u2 pointer
    movsd (%r8, %rax), %xmm3        # u2[i]
    
    xor %r9, %r9            # j = 0
.L_outer_j:
    cmp %r14, %r9
    jge .L_outer_j_done
    
    # A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    mov %rbx, %r8
    imul %r14, %r8          # i*n
    add %r9, %r8            # i*n + j
    shl $3, %r8
    
    mov %r9, %rax
    shl $3, %rax
    
    movsd (%rcx, %rax), %xmm4        # v1[j]
    mov -32(%rbp), %r8s
    movsd (%r8s, %rax), %xmm5        # v2[j]
    
    movapd %xmm2, %xmm6
    mulsd %xmm4, %xmm6             # u1[i]*v1[j]
    
    movapd %xmm3, %xmm7
    mulsd %xmm5, %xmm7             # u2[i]*v2[j]
    
    addsd %xmm6, %xmm7
    
    mov %rbx, %r8
    imul %r14, %r8
    add %r9, %r8
    shl $3, %r8
    
    addsd (%r15, %r8), %xmm7        # Add to A[i*n+j]
    movsd %xmm7, (%r15, %r8)
    
    inc %r9
    jmp .L_outer_j
    
.L_outer_j_done:
    inc %rbx
    jmp .L_outer_i
    
.L_outer_done:
    
    # ============================================
    # Step 2: x += beta * A^T * y + z
    # ============================================
    
    movsd -16(%rbp), %xmm1  # Load beta
    
    xor %rbx, %rbx          # i = 0
.L_x_update_i:
    cmp %r14, %rbx
    jge .L_x_update_done
    
    movsd (%r13, %rbx, 8), %xmm6    # z[i]
    xorpd %xmm7, %xmm7              # sum = 0
    
    xor %rax, %rax          # j = 0
.L_x_update_j:
    cmp %r14, %rax
    jge .L_x_update_j_done
    
    # A^T[i,j] = A[j,i]
    mov %rax, %r8
    imul %r14, %r8
    add %rbx, %r8
    shl $3, %r8
    
    movsd (%r15, %r8), %xmm5        # A[j,i]
    movsd (%r12, %rax, 8), %xmm4    # y[j]
    
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm7
    
    inc %rax
    jmp .L_x_update_j
    
.L_x_update_j_done:
    mulsd %xmm1, %xmm7              # beta * sum
    addsd %xmm6, %xmm7              # + z[i]
    addsd (%r11, %rbx, 8), %xmm7    # + x[i]
    movsd %xmm7, (%r11, %rbx, 8)    # x[i] = result
    
    inc %rbx
    jmp .L_x_update_i
    
.L_x_update_done:
    
    # ============================================
    # Step 3: w += alpha * A * x
    # ============================================
    
    movsd -8(%rbp), %xmm0   # Load alpha
    
    xor %rbx, %rbx          # i = 0
.L_w_update_i:
    cmp %r14, %rbx
    jge .L_w_update_done
    
    xorpd %xmm7, %xmm7      # sum = 0
    
    xor %rax, %rax          # j = 0
.L_w_update_j:
    cmp %r14, %rax
    jge .L_w_update_j_done
    
    mov %rbx, %r8
    imul %r14, %r8
    add %rax, %r8
    shl $3, %r8
    
    movsd (%r15, %r8), %xmm5        # A[i,j]
    movsd (%r11, %rax, 8), %xmm4    # x[j]
    
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm7
    
    inc %rax
    jmp .L_w_update_j
    
.L_w_update_j_done:
    mulsd %xmm0, %xmm7              # alpha * sum
    addsd (%r10, %rbx, 8), %xmm7    # + w[i]
    movsd %xmm7, (%r10, %rbx, 8)    # w[i] = result
    
    inc %rbx
    jmp .L_w_update_i
    
.L_w_update_done:
    
    # Restore registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    mov %rbp, %rsp
    pop %rbp
    ret
