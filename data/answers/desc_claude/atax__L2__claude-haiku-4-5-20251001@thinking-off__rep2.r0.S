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
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    mov r12, rdi        # r12 = m
    mov r13, rsi        # r13 = n
    mov r14, rdx        # r14 = A
    mov r15, rcx        # r15 = x
    mov rbx, r8         # rbx = y
    # r9 = tmp (already in r9)
    
    # Phase 1: Compute tmp = A * x
    # tmp[i] = sum(A[i][j] * x[j] for j in 0..n-1)
    # For each row i of A (i from 0 to m-1)
    xor r10, r10        # r10 = i (row index)
    
.phase1_loop:
    cmp r10, r12
    jge .phase1_done
    
    # Compute tmp[i] = A[i*n..i*n+n-1] . x[0..n-1]
    xorpd xmm0, xmm0   # sum = 0.0
    xor r11, r11        # r11 = j (column index)
    
.phase1_inner:
    cmp r11, r13
    jge .phase1_inner_done
    
    # Compute A[i*n + j]
    mov rax, r10
    imul rax, r13       # rax = i * n
    add rax, r11        # rax = i * n + j
    movsd xmm1, [r14 + rax*8]  # xmm1 = A[i*n + j]
    mulsd xmm1, [r15 + r11*8]  # xmm1 *= x[j]
    addsd xmm0, xmm1           # sum += xmm1
    
    inc r11
    jmp .phase1_inner
    
.phase1_inner_done:
    # Store tmp[i] = sum
    movsd [r9 + r10*8], xmm0
    inc r10
    jmp .phase1_loop
    
.phase1_done:
    # Phase 2: Compute y = A^T * tmp
    # y[j] = sum(A[i][j] * tmp[i] for i in 0..m-1)
    # For each column j (j from 0 to n-1)
    xor r10, r10        # r10 = j (column index)
    
.phase2_loop:
    cmp r10, r13
    jge .phase2_done
    
    # Compute y[j] = sum(A[i*n + j] * tmp[i] for i in 0..m-1)
    xorpd xmm0, xmm0   # sum = 0.0
    xor r11, r11        # r11 = i (row index)
    
.phase2_inner:
    cmp r11, r12
    jge .phase2_inner_done
    
    # Compute A[i*n + j]
    mov rax, r11
    imul rax, r13       # rax = i * n
    add rax, r10        # rax = i * n + j
    movsd xmm1, [r14 + rax*8]  # xmm1 = A[i*n + j]
    mulsd xmm1, [r9 + r11*8]   # xmm1 *= tmp[i]
    addsd xmm0, xmm1           # sum += xmm1
    
    inc r11
    jmp .phase2_inner
    
.phase2_inner_done:
    # Store y[j] = sum
    movsd [rbx + r10*8], xmm0
    inc r10
    jmp .phase2_loop
    
.phase2_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
