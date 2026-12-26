.global gesummv
.text

/* Arguments:
   rdi = n
   xmm0 = alpha
   xmm1 = beta
   rsi = A (pointer to double*)
   rdx = B (pointer to double*)
   rcx = tmp (pointer to double*)
   r8  = x (pointer to double*)
   r9  = y (pointer to double*)
*/

gesummv:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments in callee-saved registers
    mov %rdi, %rbx              # rbx = n
    mov %rsi, %r12              # r12 = A
    mov %rdx, %r13              # r13 = B
    mov %rcx, %r14              # r14 = tmp
    mov %r8,  %r15              # r15 = x
    mov %rdi, %r10              # r10 = n (for inner loop)
    
    # Broadcast alpha and beta
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [alpha]*4
    vbroadcastsd %xmm1, %ymm1   # ymm1 = [beta]*4
    
    # Store alpha and beta on stack for later use (xmm registers can be clobbered)
    sub $32, %rsp
    vmovsd %xmm0, (%rsp)        # store alpha (low 64 bits of ymm0 = alpha)
    vmovsd %xmm1, 8(%rsp)       # store beta  (low 64 bits of ymm1 = beta)
    
    xor %edi, %edi              # i = 0 (row index)

.outer_loop:
    cmp %rbx, %rdi
    jge .done
    
    # Compute row address for A and B
    mov %rdi, %rax
    imul %r10, %rax             # rax = i * n
    lea (%r12, %rax, 8), %rsi   # rsi = &A[i*n]
    lea (%r13, %rax, 8), %rdx   # rdx = &B[i*n]
    
    # Initialize accumulators for tmp[i] and y[i]
    vxorpd %ymm8, %ymm8, %ymm8  # ymm8 = tmp accumulator (for A row)
    vxorpd %ymm9, %ymm9, %ymm9  # ymm9 = y[i] accumulator (for B row)
    
    xor %eax, %eax              # j = 0 (column index)

.inner_loop:
    cmp %r10, %rax
    jge .inner_done
    
    # Load 4 doubles from x
    vmovupd (%r15, %rax, 8), %ymm2   # ymm2 = x[j], x[j+1], x[j+2], x[j+3]
    
    # Load 4 doubles from A row
    vmovupd (%rsi, %rax, 8), %ymm3   # ymm3 = A[i][j..j+3]
    
    # Multiply A row by x and accumulate
    vmulpd %ymm3, %ymm2, %ymm4       # ymm4 = A[i][j..j+3] * x[j..j+3]
    vaddpd %ymm4, %ymm8, %ymm8       # ymm8 += A[i][j..j+3] * x[j..j+3]
    
    # Load 4 doubles from B row
    vmovupd (%rdx, %rax, 8), %ymm3   # ymm3 = B[i][j..j+3]
    
    # Multiply B row by x and accumulate
    vmulpd %ymm3, %ymm2, %ymm4       # ymm4 = B[i][j..j+3] * x[j..j+3]
    vaddpd %ymm4, %ymm9, %ymm9       # ymm9 += B[i][j..j+3] * x[j..j+3]
    
    add $4, %rax
    jmp .inner_loop

.inner_done:
    # Horizontal sum of ymm8 → tmp[i]
    # Horizontal sum of ymm9 → y[i]
    
    # Reduce ymm8 (A row sum)
    vextractf128 $1, %ymm8, %xmm4   # xmm4 = upper 2 doubles of ymm8
    vaddpd %xmm4, %xmm8, %xmm8      # xmm8 = sum of 4 doubles → 2 doubles
    vunpckhpd %xmm8, %xmm8, %xmm5   # xmm5 = high double
    vaddsd %xmm5, %xmm8, %xmm8      # xmm8 = final sum (low double)
    
    # Reduce ymm9 (B row sum)
    vextractf128 $1, %ymm9, %xmm4   # xmm4 = upper 2 doubles of ymm9
    vaddpd %xmm4, %xmm9, %xmm9      # xmm9 = sum of 4 doubles → 2 doubles
    vunpckhpd %xmm9, %xmm9, %xmm5   # xmm5 = high double
    vaddsd %xmm5, %xmm9, %xmm9      # xmm9 = final sum (low double)
    
    # Load alpha and beta from stack
    vmovsd (%rsp), %xmm6            # xmm6 = alpha
    vmovsd 8(%rsp), %xmm7           # xmm7 = beta
    
    # tmp[i] = A row dot product
    vmovsd %xmm8, (%r14, %rdi, 8)   # tmp[i] = A[i][*] sum
    
    # y[i] = alpha * tmp[i] + beta * B_row_sum
    vmulsd %xmm6, %xmm8, %xmm8      # xmm8 = alpha * A_sum
    vmulsd %xmm7, %xmm9, %xmm9      # xmm9 = beta * B_sum
    vaddsd %xmm8, %xmm9, %xmm8      # xmm8 = alpha*A_sum + beta*B_sum
    vmovsd %xmm8, (%r9, %rdi, 8)    # y[i] = final value
    
    inc %rdi
    jmp .outer_loop

.done:
    vzeroupper
    
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
