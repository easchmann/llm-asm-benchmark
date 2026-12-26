.globl gemver
.type gemver, @function
gemver:
    push %rbp
    mov %rsp, %rbp
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    // Load stack arguments
    // [rbp+16] = w, [rbp+24] = x, [rbp+32] = y, [rbp+40] = z
    mov 16(%rbp), %r10      // w
    mov 24(%rbp), %r11      // x
    mov 32(%rbp), %r12      // y
    mov 40(%rbp), %r13      // z
    
    // Step 1: A += u1*v1^T + u2*v2^T
    // Parameters: rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    // xmm0=alpha, xmm1=beta
    
    xor %r14, %r14          // i = 0
.L_update_A_i:
    cmp %rdi, %r14
    jge .L_update_A_done
    
    mov %r14, %rax
    imul %rdi, %rax         // rax = i*n
    
    movsd (%rdx, %r14, 8), %xmm2    // xmm2 = u1[i]
    movsd (%r8, %r14, 8), %xmm3     // xmm3 = u2[i]
    
    xor %r15, %r15          // j = 0
.L_update_A_j:
    cmp %rdi, %r15
    jge .L_update_A_j_done
    
    mov %rax, %rbx
    add %r15, %rbx          // rbx = i*n+j
    
    movsd (%rcx, %r15, 8), %xmm4    // xmm4 = v1[j]
    movsd (%r9, %r15, 8), %xmm5     // xmm5 = v2[j]
    
    movapd %xmm2, %xmm6
    mulsd %xmm4, %xmm6              // xmm6 = u1[i]*v1[j]
    movapd %xmm3, %xmm7
    mulsd %xmm5, %xmm7              // xmm7 = u2[i]*v2[j]
    addsd %xmm7, %xmm6              // xmm6 += xmm7
    
    movsd (%rsi, %rbx, 8), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, (%rsi, %rbx, 8)    // A[i*n+j] += xmm6
    
    inc %r15
    jmp .L_update_A_j
.L_update_A_j_done:
    inc %r14
    jmp .L_update_A_i
.L_update_A_done:
    
    // Step 2: x += beta*A^T*y + z
    // Compute x[j] += sum_i(A[i*n+j]*y[i])*beta + z[j]
    
    xor %r14, %r14          // j = 0
.L_update_x_j:
    cmp %rdi, %r14
    jge .L_update_x_done
    
    xorpd %xmm4, %xmm4      // xmm4 = 0.0 (sum)
    
    xor %r15, %r15          // i = 0
.L_update_x_i:
    cmp %rdi, %r15
    jge .L_update_x_i_done
    
    mov %r15, %rax
    imul %rdi, %rax         // rax = i*n
    add %r14, %rax          // rax = i*n+j
    
    movsd (%rsi, %rax, 8), %xmm5    // xmm5 = A[i*n+j]
    movsd (%r12, %r15, 8), %xmm6    // xmm6 = y[i]
    
    mulsd %xmm6, %xmm5              // xmm5 = A[i*n+j]*y[i]
    addsd %xmm5, %xmm4              // xmm4 += xmm5
    
    inc %r15
    jmp .L_update_x_i
.L_update_x_i_done:
    
    mulsd %xmm1, %xmm4              // xmm4 *= beta
    movsd (%r13, %r14, 8), %xmm5    // xmm5 = z[j]
    addsd %xmm5, %xmm4              // xmm4 += z[j]
    
    movsd (%r11, %r14, 8), %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, (%r11, %r14, 8)    // x[j] += xmm4
    
    inc %r14
    jmp .L_update_x_j
.L_update_x_done:
    
    // Step 3: w += alpha*A*x
    // Compute w[i] += sum_j(A[i*n+j]*x[j])*alpha
    
    xor %r14, %r14          // i = 0
.L_update_w_i:
    cmp %rdi, %r14
    jge .L_update_w_done
    
    mov %r14, %rax
    imul %rdi, %rax         // rax = i*n
    
    xorpd %xmm4, %xmm4      // xmm4 = 0.0 (sum)
    
    xor %r15, %r15          // j = 0
.L_update_w_j:
    cmp %rdi, %r15
    jge .L_update_w_j_done
    
    mov %rax, %rbx
    add %r15, %rbx          // rbx = i*n+j
    
    movsd (%rsi, %rbx, 8), %xmm5    // xmm5 = A[i*n+j]
    movsd (%r11, %r15, 8), %xmm6    // xmm6 = x[j]
    
    mulsd %xmm6, %xmm5              // xmm5 = A[i*n+j]*x[j]
    addsd %xmm5, %xmm4              // xmm4 += xmm5
    
    inc %r15
    jmp .L_update_w_j
.L_update_w_j_done:
    
    mulsd %xmm0, %xmm4              // xmm4 *= alpha
    movsd (%r10, %r14, 8), %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, (%r10, %r14, 8)    // w[i] += xmm4
    
    inc %r14
    jmp .L_update_w_i
.L_update_w_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
