.globl gemver
.type gemver, @function
gemver:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp
    
    # Arguments (System V x86-64 calling convention):
    # rdi = n, rsi = alpha, rdx = beta, rcx = A
    # r8 = u1, r9 = v1
    # Stack: [rbp+16] = u2, [rbp+24] = v2, [rbp+32] = w, [rbp+40] = x
    #        [rbp+48] = y, [rbp+56] = z
    
    movq %rdi, %r12            # r12 = n
    movsd %xmm0, -8(%rbp)      # save alpha
    movsd %xmm1, -16(%rbp)     # save beta
    
    movq 16(%rbp), %r13        # r13 = u2
    movq 24(%rbp), %r14        # r14 = v2
    movq 32(%rbp), %rbx        # rbx = w
    movq 40(%rbp), %r10        # r10 = x
    movq 48(%rbp), %r11        # r11 = y
    movq 56(%rbp), %r15        # r15 = z
    
    cmpq $0, %r12
    jle .Ldone
    
    # Phase 1: A = A + u1*v1 + u2*v2
    xorq %rax, %rax            # i = 0
.Lloop1_i:
    cmpq %r12, %rax
    jge .Lphase2
    
    xorq %rbx, %rbx            # j = 0
.Lloop1_j:
    cmpq %r12, %rbx
    jge .Lloop1_i_next
    
    # A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    movq %rax, %rdx
    imulq %r12, %rdx
    addq %rbx, %rdx            # rdx = i*n+j
    
    movsd (%rcx,%rdx,8), %xmm0     # A[i*n+j]
    movsd (%r8,%rax,8), %xmm1      # u1[i]
    movsd (%r9,%rbx,8), %xmm2      # v1[j]
    mulsd %xmm1, %xmm2            # u1[i]*v1[j]
    movsd (%r13,%rax,8), %xmm3     # u2[i]
    movsd (%r14,%rbx,8), %xmm4     # v2[j]
    mulsd %xmm3, %xmm4            # u2[i]*v2[j]
    addsd %xmm4, %xmm2            # u1[i]*v1[j] + u2[i]*v2[j]
    addsd %xmm2, %xmm0
    movsd %xmm0, (%rcx,%rdx,8)
    
    incq %rbx
    jmp .Lloop1_j
    
.Lloop1_i_next:
    incq %rax
    jmp .Lloop1_i
    
.Lphase2:
    # x[i] += beta * A[j*n+i] * y[j] for all j
    xorq %rax, %rax            # i = 0
.Lloop2_i:
    cmpq %r12, %rax
    jge .Lphase3
    
    xorq %rbx, %rbx            # j = 0
.Lloop2_j:
    cmpq %r12, %rbx
    jge .Lloop2_i_next
    
    # x[i] += beta * A[j*n+i] * y[j]
    movq %rbx, %rdx
    imulq %r12, %rdx
    addq %rax, %rdx            # rdx = j*n+i
    
    movsd (%r10,%rax,8), %xmm0     # x[i]
    movsd -16(%rbp), %xmm1         # beta
    movsd (%rcx,%rdx,8), %xmm2     # A[j*n+i]
    movsd (%r11,%rbx,8), %xmm3     # y[j]
    mulsd %xmm3, %xmm2            # A[j*n+i]*y[j]
    mulsd %xmm1, %xmm2            # beta*A[j*n+i]*y[j]
    addsd %xmm2, %xmm0
    movsd %xmm0, (%r10,%rax,8)
    
    incq %rbx
    jmp .Lloop2_j
    
.Lloop2_i_next:
    incq %rax
    jmp .Lloop2_i
    
.Lphase3:
    # x[i] += z[i]
    xorq %rax, %rax
.Lloop3:
    cmpq %r12, %rax
    jge .Lphase4
    
    movsd (%r10,%rax,8), %xmm0     # x[i]
    movsd (%r15,%rax,8), %xmm1     # z[i]
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r10,%rax,8)
    
    incq %rax
    jmp .Lloop3
    
.Lphase4:
    # w[i] += alpha * A[i*n+j] * x[j]
    xorq %rax, %rax            # i = 0
.Lloop4_i:
    cmpq %r12, %rax
    jge .Ldone
    
    movq 32(%rbp), %rbx        # reload rbx = w
    xorq %rdx, %rdx            # j = 0
.Lloop4_j:
    cmpq %r12, %rdx
    jge .Lloop4_i_next
    
    # w[i] += alpha * A[i*n+j] * x[j]
    movq %rax, %r8
    imulq %r12, %r8
    addq %rdx, %r8             # r8 = i*n+j
    
    movsd (%rbx,%rax,8), %xmm0     # w[i]
    movsd -8(%rbp), %xmm1          # alpha
    movsd (%rcx,%r8,8), %xmm2      # A[i*n+j]
    movsd (%r10,%rdx,8), %xmm3     # x[j]
    mulsd %xmm3, %xmm2            # A[i*n+j]*x[j]
    mulsd %xmm1, %xmm2            # alpha*A[i*n+j]*x[j]
    addsd %xmm2, %xmm0
    movsd %xmm0, (%rbx,%rax,8)
    
    incq %rdx
    jmp .Lloop4_j
    
.Lloop4_i_next:
    incq %rax
    jmp .Lloop4_i
    
.Ldone:
    addq $32, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
