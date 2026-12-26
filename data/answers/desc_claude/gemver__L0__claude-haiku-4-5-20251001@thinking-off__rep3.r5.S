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
    # [rsp+8] = w (before any push)
    # [rsp+16] = x
    # [rsp+24] = y
    # [rsp+32] = z
    
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    
    # Save callee-saved registers
    mov %rbx, -8(%rbp)
    mov %r12, -16(%rbp)
    mov %r13, -24(%rbp)
    mov %r14, -32(%rbp)
    mov %r15, -40(%rbp)
    
    # Save parameters
    movsd %xmm0, -48(%rbp)   # alpha
    movsd %xmm1, -56(%rbp)   # beta
    mov %rdi, -64(%rbp)      # n
    mov %rsi, %r12           # r12 = A
    mov %rdx, %r13           # r13 = u1
    mov %rcx, %r14           # r14 = v1
    mov %r8, %r15            # r15 = u2
    mov %r9, %rbx            # rbx = v2
    
    mov 16(%rbp), %r8        # r8 = w
    mov 24(%rbp), %r9        # r9 = x
    mov 32(%rbp), %r10       # r10 = y
    mov 40(%rbp), %r11       # r11 = z
    
    mov -64(%rbp), %rdi      # rdi = n
    
    # Part 1: A[i,j] = A[i,j] + u1[i]*v1[j] + u2[i]*v2[j]
    xor %rax, %rax           # i = 0
    
.L1_outer:
    cmp %rdi, %rax
    jge .L1_done
    
    xor %rcx, %rcx           # j = 0
    movsd (%r13, %rax, 8), %xmm2   # u1[i]
    movsd (%r15, %rax, 8), %xmm3   # u2[i]
    
.L1_inner:
    cmp %rdi, %rcx
    jge .L1_next_i
    
    mov %rax, %rdx
    imul %rdi, %rdx
    add %rcx, %rdx           # rdx = i*n + j
    
    movsd (%r12, %rdx, 8), %xmm4   # A[i,j]
    movsd (%r14, %rcx, 8), %xmm5   # v1[j]
    movsd (%rbx, %rcx, 8), %xmm6   # v2[j]
    
    mulsd %xmm2, %xmm5      # u1[i] * v1[j]
    mulsd %xmm3, %xmm6      # u2[i] * v2[j]
    addsd %xmm5, %xmm4
    addsd %xmm6, %xmm4
    movsd %xmm4, (%r12, %rdx, 8)   # A[i,j] = ...
    
    inc %rcx
    jmp .L1_inner
    
.L1_next_i:
    inc %rax
    jmp .L1_outer
    
.L1_done:
    # Part 2: x[i] = x[i] + beta * A[j,i] * y[j]
    xor %rax, %rax           # i = 0
    movsd -56(%rbp), %xmm0   # beta
    
.L2_outer:
    cmp %rdi, %rax
    jge .L2_done
    
    movsd (%r9, %rax, 8), %xmm1    # x[i]
    xor %rcx, %rcx           # j = 0
    
.L2_inner:
    cmp %rdi, %rcx
    jge .L2_next_i
    
    mov %rcx, %rdx
    imul %rdi, %rdx
    add %rax, %rdx           # rdx = j*n + i
    
    movsd (%r12, %rdx, 8), %xmm2   # A[j,i]
    movsd (%r10, %rcx, 8), %xmm3   # y[j]
    
    mulsd %xmm0, %xmm2      # beta * A[j,i]
    mulsd %xmm3, %xmm2      # * y[j]
    addsd %xmm2, %xmm1      # accumulate
    
    inc %rcx
    jmp .L2_inner
    
.L2_next_i:
    movsd %xmm1, (%r9, %rax, 8)    # x[i] = ...
    inc %rax
    jmp .L2_outer
    
.L2_done:
    # Part 3: x[i] = x[i] + z[i]
    xor %rax, %rax           # i = 0
    
.L3_loop:
    cmp %rdi, %rax
    jge .L3_done
    
    movsd (%r9, %rax, 8), %xmm1    # x[i]
    movsd (%r11, %rax, 8), %xmm2   # z[i]
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r9, %rax, 8)    # x[i] += z[i]
    
    inc %rax
    jmp .L3_loop
    
.L3_done:
    # Part 4: w[i] = w[i] + alpha * A[i,j] * x[j]
    xor %rax, %rax           # i = 0
    movsd -48(%rbp), %xmm0   # alpha
    
.L4_outer:
    cmp %rdi, %rax
    jge .L4_done
    
    movsd (%r8, %rax, 8), %xmm1    # w[i]
    xor %rcx, %rcx           # j = 0
    
.L4_inner:
    cmp %rdi, %rcx
    jge .L4_next_i
    
    mov %rax, %rdx
    imul %rdi, %rdx
    add %rcx, %rdx           # rdx = i*n + j
    
    movsd (%r12, %rdx, 8), %xmm2   # A[i,j]
    movsd (%r9, %rcx, 8), %xmm3    # x[j]
    
    mulsd %xmm0, %xmm2      # alpha * A[i,j]
    mulsd %xmm3, %xmm2      # * x[j]
    addsd %xmm2, %xmm1      # accumulate
    
    inc %rcx
    jmp .L4_inner
    
.L4_next_i:
    movsd %xmm1, (%r8, %rax, 8)    # w[i] = ...
    inc %rax
    jmp .L4_outer
    
.L4_done:
    # Restore callee-saved registers
    mov -8(%rbp), %rbx
    mov -16(%rbp), %r12
    mov -24(%rbp), %r13
    mov -32(%rbp), %r14
    mov -40(%rbp), %r15
    
    mov %rbp, %rsp
    pop %rbp
    ret
