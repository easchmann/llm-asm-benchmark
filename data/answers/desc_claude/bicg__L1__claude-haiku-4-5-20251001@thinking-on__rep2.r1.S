.globl bicg
.type bicg, @function
bicg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    
    movq 16(%rbp), %r10    # r10 = r (7th argument)
    
    testq %rdi, %rdi       # test if m == 0
    jz .init_done
    
    xorpd %xmm0, %xmm0    # xmm0 = 0.0
    xorq %rax, %rax       # rax = 0
    
.init_loop:
    movsd %xmm0, (%rcx, %rax, 8)  # s[rax] = 0.0
    incq %rax
    cmpq %rdi, %rax       # compare rax with m
    jl .init_loop
    
.init_done:
    xorq %r13, %r13       # r13 = 0 (row index i)
    
.row_loop:
    cmpq %rsi, %r13       # compare i with n
    jge .row_done
    
    xorpd %xmm0, %xmm0   # xmm0 = 0.0 (accumulator for q[i])
    xorq %r12, %r12      # r12 = 0 (column index j)
    
.q_loop:
    cmpq %rdi, %r12      # compare j with m
    jge .q_done
    
    movq %r13, %rax      # rax = i
    imulq %rdi, %rax     # rax = i * m
    addq %r12, %rax      # rax = i * m + j
    
    movsd (%rdx, %rax, 8), %xmm1    # xmm1 = A[i*m + j]
    mulsd (%r9, %r12, 8), %xmm1     # xmm1 *= p[j]
    addsd %xmm1, %xmm0              # xmm0 += xmm1
    
    incq %r12
    jmp .q_loop
    
.q_done:
    movsd %xmm0, (%r8, %r13, 8)    # q[i] = xmm0
    
    movsd (%r10, %r13, 8), %xmm3   # xmm3 = r[i]
    xorq %r12, %r12                # r12 = 0 (column index j)
    
.s_loop:
    cmpq %rdi, %r12      # compare j with m
    jge .s_done
    
    movq %r13, %rax      # rax = i
    imulq %rdi, %rax     # rax = i * m
    addq %r12, %rax      # rax = i * m + j
    
    movsd (%rdx, %rax, 8), %xmm1    # xmm1 = A[i*m + j]
    movsd (%rcx, %r12, 8), %xmm2    # xmm2 = s[j]
    mulsd %xmm3, %xmm1              # xmm1 *= r[i]
    addsd %xmm1, %xmm2              # xmm2 += xmm1
    movsd %xmm2, (%rcx, %r12, 8)    # s[j] = xmm2
    
    incq %r12
    jmp .s_loop
    
.s_done:
    incq %r13
    jmp .row_loop
    
.row_done:
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
