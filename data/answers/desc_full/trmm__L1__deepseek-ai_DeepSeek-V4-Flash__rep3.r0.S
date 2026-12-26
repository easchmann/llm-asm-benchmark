    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Arguments:
    # rdi = m, rsi = n, xmm0 = alpha
    # rdx = A pointer, rcx = B pointer
    
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp
    
    # Save alpha to stack for reuse
    vmovsd  %xmm0, -8(%rbp)
    
    # Compute m * n (total elements in B)
    mov     %rdi, %rax
    imul    %rsi, %rax
    
    # Process column by column (for each column j)
    xor     %r14, %r14     # j = 0
.Lcol_loop:
    cmp     %r14, %rsi     # if (j >= n) exit
    jle     .Ldone
    
    # For each column j, compute B[i][j] for all i
    # We process from bottom to top: i = m-1 down to 0
    mov     %rdi, %r15     # i = m
    dec     %r15           # i = m-1
    
.Lrow_loop:
    cmp     $0, %r15       # if (i < 0) exit
    jl      .Lnext_col
    
    # Compute offset for B[i][j] = i * n + j
    mov     %r15, %rax
    imul    %rsi, %rax     # i * n
    add     %r14, %rax     # + j
    lea     (%rcx,%rax,8), %r13  # r13 = &B[i][j]
    
    # Initialize sum = B[i][j]
    movsd   (%r13), %xmm1
    
    # Sum loop: k = i+1 to m-1
    lea     1(%r15), %r12  # k = i+1
    xor     %xmm2, %xmm2   # sum accumulator
    
.Lsum_loop:
    cmp     %r12, %rdi     # if (k >= m) exit
    jle     .Lapply_alpha
    
    # Compute A[k][i] offset = k * m + i
    mov     %r12, %rax
    imul    %rdi, %rax     # k * m
    add     %r15, %rax     # + i
    movsd   (%rdx,%rax,8), %xmm3  # A[k][i]
    
    # Compute B[k][j] offset = k * n + j
    mov     %r12, %rax
    imul    %rsi, %rax     # k * n
    add     %r14, %rax     # + j
    movsd   (%rcx,%rax,8), %xmm4  # B[k][j]
    
    # sum += A[k][i] * B[k][j]
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    
    inc     %r12           # k++
    jmp     .Lsum_loop
    
.Lapply_alpha:
    # B[i][j] = B[i][j] + sum
    vaddsd  %xmm2, %xmm1, %xmm1
    
    # Multiply by alpha
    vmovsd  -8(%rbp), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm1
    
    # Store result
    vmovsd  %xmm1, (%r13)
    
    dec     %r15           # i--
    jmp     .Lrow_loop
    
.Lnext_col:
    inc     %r14           # j++
    jmp     .Lcol_loop
    
.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    
.size trmm, .-trmm
