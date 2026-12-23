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
    # [rsp+8] = w
    # [rsp+16] = x
    # [rsp+24] = y
    # [rsp+32] = z
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp
    
    # Save parameters
    mov %rdi, %r12           # r12 = n
    movsd %xmm0, -32(%rbp)   # save alpha
    movsd %xmm1, -24(%rbp)   # save beta
    mov %rsi, %r13           # r13 = A
    mov %rdx, %r14           # r14 = u1
    mov %rcx, %r15           # r15 = v1
    mov %r8, %rbx            # rbx = u2
    mov %r9, %r10            # r10 = v2
    
    # Load remaining parameters from stack
    mov 16(%rbp), %r8        # r8 = w
    mov 24(%rbp), %r9        # r9 = x
    mov 32(%rbp), %rax       # rax = y
    mov 40(%rbp), %rcx       # rcx = z
    
    mov %rax, -16(%rbp)      # save y
    mov %rcx, -8(%rbp)       # save z
    
    # Part 1: A[i,j] = A[i,j] + u1[i]*v1[j] + u2[i]*v2[j]
    xor %rax, %rax           # i = 0
.L1_outer:
    cmpq %r12, %rax
    jge .L1_done
    
    xor %edx, %edx           # j = 0
    movsd (%r14, %rax, 8), %xmm2   # u1[i]
    movsd (%rbx, %rax, 8), %xmm3   # u2[i]
    
.L1_inner:
    cmpq %r12, %rdx
    jge .L1_next_i
    
    mov %rax, %rcx
    imul %r12, %rcx
    add %rdx, %rcx           # rcx = i*n + j
    
    movsd (%r13, %rcx, 8), %xmm4   # A[i,j]
    movsd (%r15, %rdx, 8), %xmm5   # v1[j]
    movsd (%r10, %rdx, 8), %xmm6   # v2[j]
    
    mulsd %xmm2, %xmm5      # u1[i] * v1[j]
    mulsd %xmm3, %xmm6      # u2[i] * v2[j]
    addsd %xmm5, %xmm4
    addsd %xmm6, %xmm4
    movsd %xmm4, (%r13, %rcx, 8)   # A[i,j] = ...
    
    inc %rdx
    jmp .L1_inner
    
.L1_next_i:
    inc %rax
    jmp .L1_outer
    
.L1_done:
    # Part 2: x[i] = x[i] + beta * A[j,i] * y[j]
    xor %rax, %rax           # i = 0
    movsd -24(%rbp), %xmm0   # beta
    mov -16(%rbp), %r10      # y
    
.L2_outer:
    cmpq %r12, %rax
    jge .L2_done
    
    movsd (%r9, %rax, 8), %xmm1    # x[i]
    xor %edx, %edx           # j = 0
    
.L2_inner:
    cmpq %r12, %rdx
    jge .L2_next_i
    
    mov %rdx, %rcx
    imul %r12, %rcx
    add %rax, %rcx           # rcx = j*n + i
    
    movsd (%r13, %rcx, 8), %xmm2   # A[j,i]
    movsd (%r10, %rdx, 8), %xmm3   # y[j]
    
    mulsd %xmm0, %xmm2      # beta * A[j,i]
    mulsd %xmm3, %xmm2      # * y[j]
    addsd %xmm2, %xmm1      # accumulate
    
    inc %rdx
    jmp .L2_inner
    
.L2_next_i:
    movsd %xmm1, (%r9, %rax, 8)    # x[i] = ...
    inc %rax
    jmp .L2_outer
    
.L2_done:
    # Part 3: x[i] = x[i] + z[i]
    xor %rax, %rax           # i = 0
    mov -8(%rbp), %rcx       # z
    
.L3_loop:
    cmpq %r12, %rax
    jge .L3_done
    
    movsd (%r9, %rax, 8), %xmm1    # x[i]
    movsd (%rcx, %rax, 8), %xmm2   # z[i]
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r9, %rax, 8)    # x[i] += z[i]
    
    inc %rax
    jmp .L3_loop
    
.L3_done:
    # Part 4: w[i] = w[i] + alpha * A[i,j] * x[j]
    xor %rax, %rax           # i = 0
    movsd -32(%rbp), %xmm0   # alpha
    
.L4_outer:
    cmpq %r12, %rax
    jge .L4_done
    
    movsd (%r8, %rax, 8), %xmm1    # w[i]
    xor %edx, %edx           # j = 0
    
.L4_inner:
    cmpq %r12, %rdx
    jge .L4_next_i
    
    mov %rax, %rcx
    imul %r12, %rcx
    add %rdx, %rcx           # rcx = i*n + j
    
    movsd (%r13, %rcx, 8), %xmm2   # A[i,j]
    movsd (%r9, %rdx, 8), %xmm3    # x[j]
    
    mulsd %xmm0, %xmm2      # alpha * A[i,j]
    mulsd %xmm3, %xmm2      # * x[j]
    addsd %xmm2, %xmm1      # accumulate
    
    inc %rdx
    jmp .L4_inner
    
.L4_next_i:
    movsd %xmm1, (%r8, %rax, 8)    # w[i] = ...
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
