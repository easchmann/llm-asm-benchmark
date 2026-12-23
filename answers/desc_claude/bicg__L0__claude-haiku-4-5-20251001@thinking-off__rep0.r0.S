.globl bicg

bicg:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8 = q
    # r9 = p
    # [rsp+8] = r (from stack in System V calling convention)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov 16(%rbp), %r10          # r10 = r
    
    # Initialize s[0..m-1] = 0.0
    xorpd %xmm0, %xmm0         # xmm0 = 0.0
    mov %rdi, %r12              # r12 = m
    mov %rcx, %r13              # r13 = s
    mov $0, %r14                # r14 = i for s initialization
    
    cmp $0, %r12
    jle .init_s_done
    
.init_s_loop:
    cmp %r12, %r14
    jge .init_s_done
    movsd %xmm0, (%r13, %r14, 8)
    add $1, %r14
    jmp .init_s_loop
    
.init_s_done:
    # Main loop: for i = 0 to n-1
    mov $0, %r14                # r14 = i
    mov %rsi, %r15              # r15 = n
    mov %r8, %rbx               # rbx = q
    
    cmp $0, %r15
    jle .main_loop_done
    
.main_loop:
    cmp %r15, %r14
    jge .main_loop_done
    
    # Initialize q[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%rbx, %r14, 8)
    
    # Inner loop: for j = 0 to m-1
    mov $0, %rbx                # rbx = j
    
    cmp $0, %r12
    jle .inner_loop_done
    
.inner_loop:
    cmp %r12, %rbx
    jge .inner_loop_done
    
    # Calculate A[i*m + j]
    mov %r14, %rax
    imul %r12, %rax
    add %rbx, %rax
    
    # Load r[i] into xmm1
    mov %r14, %rax
    movsd (%r10, %rax, 8), %xmm1    # xmm1 = r[i]
    
    # Load A[i*m + j]
    mov %r14, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%rdx, %rax, 8), %xmm2    # xmm2 = A[i*m + j]
    
    # s[j] = s[j] + r[i] * A[i*m + j]
    movsd (%r13, %rbx, 8), %xmm3    # xmm3 = s[j]
    mulsd %xmm1, %xmm2              # xmm2 = r[i] * A[i*m + j]
    addsd %xmm2, %xmm3              # xmm3 = s[j] + r[i] * A[i*m + j]
    movsd %xmm3, (%r13, %rbx, 8)    # s[j] = result
    
    # q[i] = q[i] + A[i*m + j] * p[j]
    mov %r14, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%rdx, %rax, 8), %xmm2    # xmm2 = A[i*m + j]
    movsd (%r9, %rbx, 8), %xmm3     # xmm3 = p[j]
    mulsd %xmm3, %xmm2              # xmm2 = A[i*m + j] * p[j]
    
    mov %r14, %rax
    movsd (%r8, %rax, 8), %xmm3     # xmm3 = q[i]
    addsd %xmm2, %xmm3              # xmm3 = q[i] + A[i*m + j] * p[j]
    movsd %xmm3, (%r8, %rax, 8)     # q[i] = result
    
    add $1, %rbx
    jmp .inner_loop
    
.inner_loop_done:
    add $1, %r14
    jmp .main_loop
    
.main_loop_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
