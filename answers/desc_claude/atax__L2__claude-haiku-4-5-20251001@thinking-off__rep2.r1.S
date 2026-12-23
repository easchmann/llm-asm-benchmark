.globl atax
.type atax, @function
atax:
    # Arguments (System V AMD64 ABI):
    # rdi = m
    # rsi = n
    # rdx = A (pointer)
    # rcx = x (pointer)
    # r8 = y (pointer)
    # r9 = tmp (pointer)
    
    # We need to compute:
    # 1. tmp = A * x  (m-element vector)
    # 2. y = A^T * tmp (n-element vector)
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12        # r12 = m
    movq %rsi, %r13        # r13 = n
    movq %rdx, %r14        # r14 = A
    movq %rcx, %r15        # r15 = x
    movq %r8, %rbx         # rbx = y
    # r9 = tmp (already in r9)
    
    # Phase 1: Compute tmp = A * x
    # tmp[i] = sum(A[i][j] * x[j] for j in 0..n-1)
    # For each row i of A (i from 0 to m-1)
    xorq %r10, %r10        # r10 = i (row index)
    
.phase1_loop:
    cmpq %r12, %r10
    jge .phase1_done
    
    # Compute tmp[i] = A[i*n..i*n+n-1] . x[0..n-1]
    xorpd %xmm0, %xmm0   # sum = 0.0
    xorq %r11, %r11        # r11 = j (column index)
    
.phase1_inner:
    cmpq %r13, %r11
    jge .phase1_inner_done
    
    # Compute A[i*n + j]
    movq %r10, %rax
    imulq %r13, %rax       # rax = i * n
    addq %r11, %rax        # rax = i * n + j
    movsd (%r14,%rax,8), %xmm1  # xmm1 = A[i*n + j]
    mulsd (%r15,%r11,8), %xmm1  # xmm1 *= x[j]
    addsd %xmm1, %xmm0           # sum += xmm1
    
    incq %r11
    jmp .phase1_inner
    
.phase1_inner_done:
    # Store tmp[i] = sum
    movsd %xmm0, (%r9,%r10,8)
    incq %r10
    jmp .phase1_loop
    
.phase1_done:
    # Phase 2: Compute y = A^T * tmp
    # y[j] = sum(A[i][j] * tmp[i] for i in 0..m-1)
    # For each column j (j from 0 to n-1)
    xorq %r10, %r10        # r10 = j (column index)
    
.phase2_loop:
    cmpq %r13, %r10
    jge .phase2_done
    
    # Compute y[j] = sum(A[i*n + j] * tmp[i] for i in 0..m-1)
    xorpd %xmm0, %xmm0   # sum = 0.0
    xorq %r11, %r11        # r11 = i (row index)
    
.phase2_inner:
    cmpq %r12, %r11
    jge .phase2_inner_done
    
    # Compute A[i*n + j]
    movq %r11, %rax
    imulq %r13, %rax       # rax = i * n
    addq %r10, %rax        # rax = i * n + j
    movsd (%r14,%rax,8), %xmm1  # xmm1 = A[i*n + j]
    mulsd (%r9,%r11,8), %xmm1   # xmm1 *= tmp[i]
    addsd %xmm1, %xmm0           # sum += xmm1
    
    incq %r11
    jmp .phase2_inner
    
.phase2_inner_done:
    # Store y[j] = sum
    movsd %xmm0, (%rbx,%r10,8)
    incq %r10
    jmp .phase2_loop
    
.phase2_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
