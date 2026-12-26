.globl gemver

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
    # stack+8 = w
    # stack+16 = x
    # stack+24 = y
    # stack+32 = z
    
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12        # n
    movsd %xmm0, -8(%rbp) # alpha
    movsd %xmm1, -16(%rbp) # beta
    mov %rsi, %r13       # A
    mov %rdx, %r14       # u1
    mov %rcx, %r15       # v1
    mov %r8, %rbx        # u2
    mov %r9, %rax
    mov %rax, -24(%rbp)  # v2
    
    # Load w, x, y, z from stack
    mov 32(%rbp), %r8    # w
    mov 40(%rbp), %r9    # x
    mov 48(%rbp), %r10   # y
    mov 56(%rbp), %r11   # z
    
    mov -24(%rbp), %rax
    mov %rax, -32(%rbp)  # v2 in local
    
    # Step 1: A = A + u1*v1^T + u2*v2^T
    # For each i from 0 to n-1:
    #   For each j from 0 to n-1:
    #     A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    
    xor %rcx, %rcx       # i = 0
.loop_i_step1:
    cmp %r12, %rcx
    jge .end_step1
    
    xor %rdx, %rdx       # j = 0
.loop_j_step1:
    cmp %r12, %rdx
    jge .next_i_step1
    
    # Calculate A[i*n+j]
    mov %rcx, %rax
    imul %r12, %rax
    add %rdx, %rax
    
    # Load A[i*n+j]
    movsd (%r13,%rax,8), %xmm2
    
    # Load u1[i]
    movsd (%r14,%rcx,8), %xmm3
    
    # Load v1[j]
    movsd (%r15,%rdx,8), %xmm4
    
    # u1[i] * v1[j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    # Load u2[i]
    movsd (%rbx,%rcx,8), %xmm3
    
    # Load v2[j]
    mov -32(%rbp), %rax
    movsd (%rax,%rdx,8), %xmm4
    
    # u2[i] * v2[j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    # Store A[i*n+j]
    mov %rcx, %rax
    imul %r12, %rax
    add %rdx, %rax
    movsd %xmm2, (%r13,%rax,8)
    
    inc %rdx
    jmp .loop_j_step1
    
.next_i_step1:
    inc %rcx
    jmp .loop_i_step1
    
.end_step1:
    # Step 2: x = x + beta*A^T*y + z
    # For each i from 0 to n-1:
    #   temp = 0
    #   For each j from 0 to n-1:
    #     temp += A[j*n+i]*y[j]
    #   x[i] += beta*temp + z[i]
    
    xor %rcx, %rcx       # i = 0
.loop_i_step2:
    cmp %r12, %rcx
    jge .end_step2
    
    pxor %xmm2, %xmm2    # temp = 0
    
    xor %rdx, %rdx       # j = 0
.loop_j_step2:
    cmp %r12, %rdx
    jge .compute_x_step2
    
    # Load A[j*n+i]
    mov %rdx, %rax
    imul %r12, %rax
    add %rcx, %rax
    movsd (%r13,%rax,8), %xmm3
    
    # Load y[j]
    movsd (%r10,%rdx,8), %xmm4
    
    # A[j*n+i] * y[j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rdx
    jmp .loop_j_step2
    
.compute_x_step2:
    # temp is in xmm2
    # beta is in memory at -16(%rbp)
    movsd -16(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    # Load x[i]
    movsd (%r9,%rcx,8), %xmm3
    
    # Load z[i]
    movsd (%r11,%rcx,8), %xmm4
    
    # x[i] += beta*temp + z[i]
    addsd %xmm4, %xmm2
    addsd %xmm3, %xmm2
    
    # Store x[i]
    movsd %xmm2, (%r9,%rcx,8)
    
    inc %rcx
    jmp .loop_i_step2
    
.end_step2:
    # Step 3: w = w + alpha*A*x
    # For each i from 0 to n-1:
    #   temp = 0
    #   For each j from 0 to n-1:
    #     temp += A[i*n+j]*x[j]
    #   w[i] += alpha*temp
    
    xor %rcx, %rcx       # i = 0
.loop_i_step3:
    cmp %r12, %rcx
    jge .end_step3
    
    pxor %xmm2, %xmm2    # temp = 0
    
    xor %rdx, %rdx       # j = 0
.loop_j_step3:
    cmp %r12, %rdx
    jge .compute_w_step3
    
    # Load A[i*n+j]
    mov %rcx, %rax
    imul %r12, %rax
    add %rdx, %rax
    movsd (%r13,%rax,8), %xmm3
    
    # Load x[j]
    movsd (%r9,%rdx,8), %xmm4
    
    # A[i*n+j] * x[j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %rdx
    jmp .loop_j_step3
    
.compute_w_step3:
    # temp is in xmm2
    # alpha is in memory at -8(%rbp)
    movsd -8(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    # Load w[i]
    movsd (%r8,%rcx,8), %xmm3
    
    # w[i] += alpha*temp
    addsd %xmm3, %xmm2
    
    # Store w[i]
    movsd %xmm2, (%r8,%rcx,8)
    
    inc %rcx
    jmp .loop_i_step3
    
.end_step3:
    # Restore registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
    mov %rbp, %rsp
    pop %rbp
    ret
