.globl gemver

gemver:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # [rsp+8] = w (before push %rbp)
    # [rsp+16] = x (before push %rbp)
    # [rsp+24] = y (before push %rbp)
    # [rsp+32] = z (before push %rbp)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp
    
    # Save parameters to stack (easier access)
    movsd %xmm0, -56(%rbp)   # save alpha
    movsd %xmm1, -48(%rbp)   # save beta
    mov %rdi, -40(%rbp)      # save n
    mov %rsi, -32(%rbp)      # save A
    mov %rdx, -24(%rbp)      # save u1
    mov %rcx, -16(%rbp)      # save v1
    mov %r8, -8(%rbp)        # save u2
    mov %r9, %r12            # r12 = v2
    
    mov 16(%rbp), %r13       # r13 = w
    mov 24(%rbp), %r14       # r14 = x
    mov 32(%rbp), %r15       # r15 = y
    mov 40(%rbp), %rbx       # rbx = z
    
    mov -40(%rbp), %rdi      # rdi = n
    
    # Part 1: A[i,j] = A[i,j] + u1[i]*v1[j] + u2[i]*v2[j]
    xor %rax, %rax           # i = 0
    mov -32(%rbp), %rsi      # rsi = A
    mov -24(%rbp), %rcx      # rcx = u1
    mov -16(%rbp), %rdx      # rdx = v1
    mov -8(%rbp), %r8        # r8 = u2
    
.L1_outer:
    cmp %rdi, %rax
    jge .L1_done
    
    xor %r9, %r9             # j = 0
    movsd (%rcx, %rax, 8), %xmm2   # u1[i]
    movsd (%r8, %rax, 8), %xmm3    # u2[i]
    
.L1_inner:
    cmp %rdi, %r9
    jge .L1_next_i
    
    mov %rax, %r10
    imul %rdi, %r10
    add %r9, %r10            # r10 = i*n + j
    
    movsd (%rsi, %r10, 8), %xmm4   # A[i,j]
    movsd (%rdx, %r9, 8), %xmm5    # v1[j]
    movsd (%r12, %r9, 8), %xmm6    # v2[j]
    
    mulsd %xmm2, %xmm5      # u1[i] * v1[j]
    mulsd %xmm3, %xmm6      # u2[i] * v2[j]
    addsd %xmm5, %xmm4
    addsd %xmm6, %xmm4
    movsd %xmm4, (%rsi, %r10, 8)   # A[i,j] = ...
    
    inc %r9
    jmp .L1_inner
    
.L1_next_i:
    inc %rax
    jmp .L1_outer
    
.L1_done:
    # Part 2: x[i] = x[i] + beta * A[j,i] * y[j]
    xor %rax, %rax           # i = 0
    movsd -48(%rbp), %xmm0   # beta
    mov -32(%rbp), %rsi      # rsi = A
    
.L2_outer:
    cmp %rdi, %rax
    jge .L2_done
    
    movsd (%r14, %rax, 8), %xmm1    # x[i]
    xor %r9, %r9             # j = 0
    
.L2_inner:
    cmp %rdi, %r9
    jge .L2_next_i
    
    mov %r9, %r10
    imul %rdi, %r10
    add %rax, %r10           # r10 = j*n + i
    
    movsd (%rsi, %r10, 8), %xmm2   # A[j,i]
    movsd (%r15, %r9, 8), %xmm3    # y[j]
    
    mulsd %xmm0, %xmm2      # beta * A[j,i]
    mulsd %xmm3, %xmm2      # * y[j]
    addsd %xmm2, %xmm1      # accumulate
    
    inc %r9
    jmp .L2_inner
    
.L2_next_i:
    movsd %xmm1, (%r14, %rax, 8)    # x[i] = ...
    inc %rax
    jmp .L2_outer
    
.L2_done:
    # Part 3: x[i] = x[i] + z[i]
    xor %rax, %rax           # i = 0
    
.L3_loop:
    cmp %rdi, %rax
    jge .L3_done
    
    movsd (%r14, %rax, 8), %xmm1    # x[i]
    movsd (%rbx, %rax, 8), %xmm2    # z[i]
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r14, %rax, 8)    # x[i] += z[i]
    
    inc %rax
    jmp .L3_loop
    
.L3_done:
    # Part 4: w[i] = w[i] + alpha * A[i,j] * x[j]
    xor %rax, %rax           # i = 0
    movsd -56(%rbp), %xmm0   # alpha
    mov -32(%rbp), %rsi      # rsi = A
    
.L4_outer:
    cmp %rdi, %rax
    jge .L4_done
    
    movsd (%r13, %rax, 8), %xmm1    # w[i]
    xor %r9, %r9             # j = 0
    
.L4_inner:
    cmp %rdi, %r9
    jge .L4_next_i
    
    mov %rax, %r10
    imul %rdi, %r10
    add %r9, %r10            # r10 = i*n + j
    
    movsd (%rsi, %r10, 8), %xmm2   # A[i,j]
    movsd (%r14, %r9, 8), %xmm3    # x[j]
    
    mulsd %xmm0, %xmm2      # alpha * A[i,j]
    mulsd %xmm3, %xmm2      # * x[j]
    addsd %xmm2, %xmm1      # accumulate
    
    inc %r9
    jmp .L4_inner
    
.L4_next_i:
    movsd %xmm1, (%r13, %rax, 8)    # w[i] = ...
    inc %rax
    jmp .L4_outer
    
.L4_done:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
