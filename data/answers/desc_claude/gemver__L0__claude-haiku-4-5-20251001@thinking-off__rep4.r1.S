.globl gemver

gemver:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = A
    # r8 = u1
    # r9 = v1
    # rsp+8 = u2
    # rsp+16 = v2
    # rsp+24 = w
    # rsp+32 = x
    # rsp+40 = y
    # rsp+48 = z
    
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov 8(%rbp), %r10        # u2
    mov 16(%rbp), %r11       # v2
    mov 24(%rbp), %r12       # w
    mov 32(%rbp), %r13       # x
    mov 40(%rbp), %r14       # y
    mov 48(%rbp), %r15       # z
    
    # Save alpha and beta on stack
    movsd %xmm0, -8(%rbp)
    movsd %xmm1, -16(%rbp)
    
    # First loop: A[i*n+j] = A[i*n+j] + u1[i]*v1[j] + u2[i]*v2[j]
    xor %rbx, %rbx          # i = 0
.L1_outer:
    cmp %rdi, %rbx
    jge .L1_done
    
    xor %rax, %rax          # j = 0
.L1_inner:
    cmp %rdi, %rax
    jge .L1_inner_done
    
    # Calculate index: i*n + j
    mov %rbx, %rdx
    imul %rdi, %rdx
    add %rax, %rdx
    
    # Load A[i*n+j]
    movsd (%rcx, %rdx, 8), %xmm2
    
    # Load u1[i]
    movsd (%r8, %rbx, 8), %xmm3
    # Load v1[j]
    movsd (%r9, %rax, 8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    # Load u2[i]
    movsd (%r10, %rbx, 8), %xmm3
    # Load v2[j]
    movsd (%r11, %rax, 8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    # Store A[i*n+j]
    movsd %xmm2, (%rcx, %rdx, 8)
    
    inc %rax
    jmp .L1_inner
    
.L1_inner_done:
    inc %rbx
    jmp .L1_outer
    
.L1_done:
    # Second loop: x[i] = x[i] + beta * A[j*n+i] * y[j]
    xor %rbx, %rbx          # i = 0
.L2_outer:
    cmp %rdi, %rbx
    jge .L2_done
    
    xor %rax, %rax          # j = 0
.L2_inner:
    cmp %rdi, %rax
    jge .L2_inner_done
    
    # Calculate index: j*n + i
    mov %rax, %rdx
    imul %rdi, %rdx
    add %rbx, %rdx
    
    # Load beta
    movsd -16(%rbp), %xmm2
    
    # Load A[j*n+i]
    movsd (%rcx, %rdx, 8), %xmm3
    mulsd %xmm2, %xmm3
    
    # Load y[j]
    movsd (%r14, %rax, 8), %xmm4
    mulsd %xmm3, %xmm4
    
    # Load x[i] and add
    movsd (%r13, %rbx, 8), %xmm2
    addsd %xmm4, %xmm2
    
    # Store x[i]
    movsd %xmm2, (%r13, %rbx, 8)
    
    inc %rax
    jmp .L2_inner
    
.L2_inner_done:
    inc %rbx
    jmp .L2_outer
    
.L2_done:
    # Third loop: x[i] = x[i] + z[i]
    xor %rbx, %rbx          # i = 0
.L3_loop:
    cmp %rdi, %rbx
    jge .L3_done
    
    movsd (%r13, %rbx, 8), %xmm2
    movsd (%r15, %rbx, 8), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r13, %rbx, 8)
    
    inc %rbx
    jmp .L3_loop
    
.L3_done:
    # Fourth loop: w[i] = w[i] + alpha * A[i*n+j] * x[j]
    xor %rbx, %rbx          # i = 0
.L4_outer:
    cmp %rdi, %rbx
    jge .L4_done
    
    xor %rax, %rax          # j = 0
.L4_inner:
    cmp %rdi, %rax
    jge .L4_inner_done
    
    # Calculate index: i*n + j
    mov %rbx, %rdx
    imul %rdi, %rdx
    add %rax, %rdx
    
    # Load alpha
    movsd -8(%rbp), %xmm2
    
    # Load A[i*n+j]
    movsd (%rcx, %rdx, 8), %xmm3
    mulsd %xmm2, %xmm3
    
    # Load x[j]
    movsd (%r13, %rax, 8), %xmm4
    mulsd %xmm3, %xmm4
    
    # Load w[i] and add
    movsd (%r12, %rbx, 8), %xmm2
    addsd %xmm4, %xmm2
    
    # Store w[i]
    movsd %xmm2, (%r12, %rbx, 8)
    
    inc %rax
    jmp .L4_inner
    
.L4_inner_done:
    inc %rbx
    jmp .L4_outer
    
.L4_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $32, %rsp
    pop %rbp
    ret
