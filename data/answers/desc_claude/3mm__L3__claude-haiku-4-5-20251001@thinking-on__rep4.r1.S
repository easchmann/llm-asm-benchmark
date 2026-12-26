.globl mm3
mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save size parameters to callee-saved registers
    movq %rdi, %r10        # r10 = ni
    movq %rsi, %r11        # r11 = nj
    movq %rdx, %r12        # r12 = nk
    movq %rcx, %r13        # r13 = nl
    movq %r8, %r14         # r14 = nm
    movq %r9, %r15         # r15 = E pointer
    
    # Step 1: Compute E = A * B
    # E is ni x nj, A is ni x nk, B is nk x nj
    movq 16(%rbp), %rax    # rax = A pointer
    movq 24(%rbp), %rbx    # rbx = B pointer
    
    xorq %rcx, %rcx        # i = 0
.loop1_i:
    cmpq %r10, %rcx
    jge .end_step1
    
    xorq %rdx, %rdx        # j = 0
.loop1_j:
    cmpq %r11, %rdx
    jge .end_step1_j
    
    # Compute index for E[i*nj + j]
    movq %rcx, %rsi
    imulq %r11, %rsi
    addq %rdx, %rsi
    
    # Initialize accumulator for E[i][j]
    xorpd %xmm0, %xmm0
    
    xorq %r8, %r8          # k = 0
.loop1_k:
    cmpq %r12, %r8
    jge .end_step1_k
    
    # Load A[i*nk + k]
    movq %rcx, %r9
    imulq %r12, %r9
    addq %r8, %r9
    movsd (%rax,%r9,8), %xmm1
    
    # Load B[k*nj + j]
    movq %r8, %r9
    imulq %r11, %r9
    addq %rdx, %r9
    movsd (%rbx,%r9,8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r8
    jmp .loop1_k
    
.end_step1_k:
    # Store E[i*nj + j]
    movsd %xmm0, (%r15,%rsi,8)
    
    incq %rdx
    jmp .loop1_j
    
.end_step1_j:
    incq %rcx
    jmp .loop1_i
    
.end_step1:
    # Step 2: Compute F = C * D
    # F is nj x nl, C is nj x nm, D is nm x nl
    movq 40(%rbp), %rax    # rax = C pointer
    movq 48(%rbp), %rbx    # rbx = D pointer
    movq 32(%rbp), %rcx    # rcx = F pointer
    
    xorq %rdx, %rdx        # j = 0
.loop2_j:
    cmpq %r11, %rdx
    jge .end_step2
    
    xorq %r9, %r9          # l = 0
.loop2_l:
    cmpq %r13, %r9
    jge .end_step2_l
    
    # Compute index for F[j*nl + l]
    movq %rdx, %rsi
    imulq %r13, %rsi
    addq %r9, %rsi
    
    # Initialize accumulator for F[j][l]
    xorpd %xmm0, %xmm0
    
    xorq %r8, %r8          # m = 0
.loop2_m:
    cmpq %r14, %r8
    jge .end_step2_m
    
    # Load C[j*nm + m]
    movq %rdx, %r10
    imulq %r14, %r10
    addq %r8, %r10
    movsd (%rax,%r10,8), %xmm1
    
    # Load D[m*nl + l]
    movq %r8, %r10
    imulq %r13, %r10
    addq %r9, %r10
    movsd (%rbx,%r10,8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r8
    jmp .loop2_m
    
.end_step2_m:
    # Store F[j*nl + l]
    movsd %xmm0, (%rcx,%rsi,8)
    
    incq %r9
    jmp .loop2_l
    
.end_step2_l:
    incq %rdx
    jmp .loop2_j
    
.end_step2:
    # Step 3: Compute G = E * F
    # G is ni x nl, E is ni x nj, F is nj x nl
    movq 56(%rbp), %rax    # rax = G pointer
    movq 32(%rbp), %rbx    # rbx = F pointer
    
    xorq %rcx, %rcx        # i = 0
.loop3_i:
    cmpq %r10, %rcx
    jge .end_step3
    
    xorq %rdx, %rdx        # l = 0
.loop3_l:
    cmpq %r13, %rdx
    jge .end_step3_l
    
    # Compute index for G[i*nl + l]
    movq %rcx, %rsi
    imulq %r13, %rsi
    addq %rdx, %rsi
    
    # Initialize accumulator for G[i][l]
    xorpd %xmm0, %xmm0
    
    xorq %r8, %r8          # j = 0
.loop3_j:
    cmpq %r11, %r8
    jge .end_step3_j
    
    # Load E[i*nj + j]
    movq %rcx, %r9
    imulq %r11, %r9
    addq %r8, %r9
    movsd (%r15,%r9,8), %xmm1
    
    # Load F[j*nl + l]
    movq %r8, %r9
    imulq %r13, %r9
    addq %rdx, %r9
    movsd (%rbx,%r9,8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    incq %r8
    jmp .loop3_j
    
.end_step3_j:
    # Store G[i*nl + l]
    movsd %xmm0, (%rax,%rsi,8)
    
    incq %rdx
    jmp .loop3_l
    
.end_step3_l:
    incq %rcx
    jmp .loop3_i
    
.end_step3:
    # Restore registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
