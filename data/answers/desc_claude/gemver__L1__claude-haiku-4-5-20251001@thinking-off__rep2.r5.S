.globl gemver

.section .text
.align 16
gemver:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # Stack (8(%rsp), 16(%rsp), etc.): w, x, y, z
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    subq $32, %rsp           # Align stack to 16 bytes and space for locals
    
    # Save alpha and beta
    movsd %xmm0, -40(%rbp)   # alpha
    movsd %xmm1, -48(%rbp)   # beta
    
    # Load remaining arguments from original stack
    mov 16(%rbp), %r10       # w (at original rsp+8, which is rbp+16 after our setup)
    mov 24(%rbp), %r11       # x
    mov 32(%rbp), %r12       # y
    mov 40(%rbp), %r13       # z
    
    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # r10 = w, r11 = x, r12 = y, r13 = z
    
    mov %rdi, %r14           # r14 = n
    xor %r15, %r15           # r15 = i counter
    
    # Step 1: Update A[i][j] <- A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
    cmp $0, %r14
    je step2
    
loop_i_update_A:
    cmp %r14, %r15
    jge step2
    
    movsd (%rdx,%r15,8), %xmm2     # u1[i]
    movsd (%r8,%r15,8), %xmm3      # u2[i]
    
    xor %rbx, %rbx                  # j counter
    
loop_j_update_A:
    cmp %r14, %rbx
    jge next_i_update_A
    
    # Calculate offset: i*n + j
    mov %r15, %rax
    imul %r14, %rax
    add %rbx, %rax
    
    movsd (%rsi,%rax,8), %xmm4     # A[i*n + j]
    movsd (%rcx,%rbx,8), %xmm5     # v1[j]
    movsd (%r9,%rbx,8), %xmm6      # v2[j]
    
    mulsd %xmm2, %xmm5             # u1[i] * v1[j]
    mulsd %xmm3, %xmm6             # u2[i] * v2[j]
    addsd %xmm5, %xmm4
    addsd %xmm6, %xmm4
    
    movsd %xmm4, (%rsi,%rax,8)     # A[i*n + j] = result
    
    inc %rbx
    jmp loop_j_update_A
    
next_i_update_A:
    inc %r15
    jmp loop_i_update_A
    
    # Step 2: x[i] <- x[i] + beta * sum_j(A[j][i] * y[j])
step2:
    movsd -48(%rbp), %xmm1         # beta
    xor %r15, %r15
    
loop_i_step2:
    cmp %r14, %r15
    jge step3
    
    xorpd %xmm4, %xmm4             # sum = 0
    xor %rbx, %rbx                  # j counter
    
loop_j_step2:
    cmp %r14, %rbx
    jge next_i_step2
    
    # Calculate offset: j*n + i
    mov %rbx, %rax
    imul %r14, %rax
    add %r15, %rax
    
    movsd (%rsi,%rax,8), %xmm5     # A[j*n + i] = A[j][i]
    movsd (%r12,%rbx,8), %xmm6     # y[j]
    
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    inc %rbx
    jmp loop_j_step2
    
next_i_step2:
    movsd (%r11,%r15,8), %xmm5     # x[i]
    mulsd %xmm1, %xmm4             # beta * sum
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r11,%r15,8)
    
    inc %r15
    jmp loop_i_step2
    
    # Step 3: x[i] <- x[i] + z[i]
step3:
    xor %r15, %r15
    
loop_i_step3:
    cmp %r14, %r15
    jge step4
    
    movsd (%r11,%r15,8), %xmm4     # x[i]
    movsd (%r13,%r15,8), %xmm5     # z[i]
    addsd %xmm5, %xmm4
    movsd %xmm4, (%r11,%r15,8)
    
    inc %r15
    jmp loop_i_step3
    
    # Step 4: w[i] <- w[i] + alpha * sum_j(A[i][j] * x[j])
step4:
    movsd -40(%rbp), %xmm0         # alpha
    xor %r15, %r15
    
loop_i_step4:
    cmp %r14, %r15
    jge done
    
    xorpd %xmm4, %xmm4             # sum = 0
    xor %rbx, %rbx                  # j counter
    
loop_j_step4:
    cmp %r14, %rbx
    jge next_i_step4
    
    # Calculate offset: i*n + j
    mov %r15, %rax
    imul %r14, %rax
    add %rbx, %rax
    
    movsd (%rsi,%rax,8), %xmm5     # A[i*n + j]
    movsd (%r11,%rbx,8), %xmm6     # x[j]
    
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
    inc %rbx
    jmp loop_j_step4
    
next_i_step4:
    movsd (%r10,%r15,8), %xmm5     # w[i]
    mulsd %xmm0, %xmm4             # alpha * sum
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r10,%r15,8)
    
    inc %r15
    jmp loop_i_step4
    
done:
    addq $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
