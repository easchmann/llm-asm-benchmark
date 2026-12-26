.globl bicg
.text
bicg:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8 = q
    # r9 = p
    # Stack: [rsp] = r (before any push)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12      # r12 = m
    mov %rsi, %r13     # r13 = n
    mov %rdx, %r14     # r14 = A
    mov %rcx, %r15     # r15 = s
    mov %r8, %rbx      # rbx = q
    mov %r9, %r10      # r10 = p
    mov 56(%rbp), %r11 # r11 = r (6 pushes * 8 bytes + 8 for rbp)
    
    # Check if m or n is 0
    test %r12, %r12
    jz .Ldone
    test %r13, %r13
    jz .Ldone
    
    # Initialize i = 0 for outer loop (computing s = A^T * r)
    xor %rax, %rax
    
.Lloop_s:
    cmp %rax, %r12
    jge .Lcompute_q
    
    # s[i] = sum of A[j*m + i] * r[j] for j = 0 to n-1
    xorpd %xmm0, %xmm0  # accumulator for s[i]
    xor %rcx, %rcx      # j = 0
    
.Linner_s:
    cmp %rcx, %r13
    jge .Lstore_s
    
    # A[j*m + i] is at A + j*m*8 + i*8
    mov %rcx, %rdx
    imul %r12, %rdx     # rdx = j * m
    add %rax, %rdx      # rdx = j * m + i
    movsd (%r14,%rdx,8), %xmm1  # xmm1 = A[j*m + i]
    movsd (%r11,%rcx,8), %xmm2  # xmm2 = r[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .Linner_s
    
.Lstore_s:
    movsd %xmm0, (%r15,%rax,8)  # s[i] = accumulator
    inc %rax
    jmp .Lloop_s
    
.Lcompute_q:
    # Now compute q = A * p
    # q[i] = sum of A[i*m + j] * p[j] for j = 0 to m-1
    xor %rax, %rax      # i = 0
    
.Lloop_q:
    cmp %rax, %r13
    jge .Ldone
    
    xorpd %xmm0, %xmm0  # accumulator for q[i]
    xor %rcx, %rcx      # j = 0
    
.Linner_q:
    cmp %rcx, %r12
    jge .Lstore_q
    
    # A[i*m + j] is at A + i*m*8 + j*8
    mov %rax, %rdx
    imul %r12, %rdx     # rdx = i * m
    add %rcx, %rdx      # rdx = i * m + j
    movsd (%r14,%rdx,8), %xmm1  # xmm1 = A[i*m + j]
    movsd (%r10,%rcx,8), %xmm2  # xmm2 = p[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .Linner_q
    
.Lstore_q:
    movsd %xmm0, (%rbx,%rax,8)   # q[i] = accumulator
    inc %rax
    jmp .Lloop_q
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
