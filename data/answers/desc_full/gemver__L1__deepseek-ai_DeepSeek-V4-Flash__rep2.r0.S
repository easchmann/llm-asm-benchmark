    .text
    .globl gemver
    .type gemver, @function

gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp                # local storage for pointers and temps
    
    # Save arguments
    mov     %rdi, -8(%rbp)           # n
    movsd   %xmm0, -16(%rbp)         # alpha
    movsd   %xmm1, -24(%rbp)         # beta
    mov     %rdx, -32(%rbp)          # A
    mov     %rcx, -40(%rbp)          # u1
    mov     %r8,  -48(%rbp)          # v1
    mov     %r9,  -56(%rbp)          # u2
    
    # Additional args: v2, w, x, y, z
    mov     16(%rbp), %rax           # v2
    mov     %rax, -64(%rbp)
    mov     24(%rbp), %rax           # w
    mov     %rax, (%rsp)
    mov     32(%rbp), %rax           # x
    mov     %rax, 8(%rsp)
    mov     40(%rbp), %rax           # y
    mov     %rax, 16(%rsp)
    mov     48(%rbp), %rax           # z
    mov     %rax, 24(%rsp)
    
    # Recompute pointers for u2, v2 since we shifted
    mov     -56(%rbp), %r15          # u2
    mov     -64(%rbp), %r14          # v2
    
    # --- Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ---
    mov     -8(%rbp), %r12           # n
    test    %r12, %r12
    jle     .Lx_loop                # if n <= 0 skip updates (but n>=1 per spec)
    
    xor     %r13d, %r13d             # i = 0
.LA_row_loop:
    # compute row offset i*n
    mov     %r13, %rax
    imul    %r12, %rax
    shl     $3, %rax                 # 8* i*n
    mov     -32(%rbp), %rbx          # A base
    add     %rax, %rbx               # &A[i][0]
    
    # load u1[i], u2[i]
    mov     -40(%rbp), %rcx
    movsd   (%rcx,%r13,8), %xmm0     # u1[i]
    mov     %r15, %rcx
    movsd   (%rcx,%r13,8), %xmm1     # u2[i]
    
    xor     %r14d, %r14d             # j = 0
.LA_col_loop:
    # load A[i][j], u1[i]*v1[j], u2[i]*v2[j]
    movsd   (%rbx,%r14,8), %xmm2     # A[i][j]
    mov     -48(%rbp), %rcx          # v1
    movsd   (%rcx,%r14,8), %xmm3     # v1[j]
    mulsd   %xmm0, %xmm3             # u1[i]*v1[j]
    addpd   %xmm3, %xmm2             # A[i][j] + u1[i]*v1[j]
    
    mov     -64(%rbp), %rcx          # v2
    movsd   (%rcx,%r14,8), %xmm3     # v2[j]
    mulsd   %xmm1, %xmm3             # u2[i]*v2[j]
    addpd   %xmm3, %xmm2             # A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
    
    movsd   %xmm2, (%rbx,%r14,8)     # store back
    inc     %r14
    cmp     %r12, %r14
    jl      .LA_col_loop
    
    inc     %r13
    cmp     %r12, %r13
    jl      .LA_row_loop
    
.Lx_loop:
    # --- Step 2: x[i] += beta * sum_j A[j][i] * y[j] ---
    mov     -8(%rbp), %r12           # n
    movsd   -24(%rbp), %xmm15        # beta
    
    xor     %r13d, %r13d             # i = 0
.LX_outer:
    # temp sum = 0
    xorpd   %xmm14, %xmm14           # sum = 0
    xor     %r14d, %r14d             # j = 0
.LX_inner:
    # A[j][i] = A[j*n + i]
    mov     %r14, %rax
    imul    %r12, %rax
    add     %r13, %rax               # j*n + i
    salq    $3, %rax
    mov     -32(%rbp), %rbx          # A
    movsd   (%rbx,%rax), %xmm0       # A[j][i]
    
    mov     16(%rsp), %rcx           # y
    movsd   (%rcx,%r14,8), %xmm1     # y[j]
    mulsd   %xmm1, %xmm0             # A[j][i]*y[j]
    addsd   %xmm0, %xmm14            # sum += ...
    
    inc     %r14
    cmp     %r12, %r14
    jl      .LX_inner
    
    # x[i] += beta * sum
    mov     8(%rsp), %rcx            # x
    movsd   (%rcx,%r13,8), %xmm0     # x[i]
    mulsd   %xmm15, %xmm14           # beta*sum
    addsd   %xmm14, %xmm0
    movsd   %xmm0, (%rcx,%r13,8)
    
    # after step 2, also step 3: x[i] += z[i]
    mov     24(%rsp), %rcx           # z
    movsd   (%rcx,%r13,8), %xmm1
    mov     8(%rsp), %rdx
    movsd   (%rdx,%r13,8), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdx,%r13,8)
    
    inc     %r13
    cmp     %r12, %r13
    jl      .LX_outer
    
.LW_loop:
    # --- Step 4: w[i] += alpha * sum_j A[i][j] * x[j] ---
    mov     -8(%rbp), %r12           # n
    movsd   -16(%rbp), %xmm15        # alpha
    
    xor     %r13d, %r13d             # i = 0
.LW_outer:
    xorpd   %xmm14, %xmm14           # sum = 0
    xor     %r14d, %r14d             # j = 0
    # A[i][j] = A[i*n + j]
    mov     %r13, %rax
    imul    %r12, %rax
    shl     $3, %rax
    mov     -32(%rbp), %rbx
    add     %rax, %rbx               # &A[i][0]
    
.LW_inner:
    movsd   (%rbx,%r14,8), %xmm0     # A[i][j]
    mov     8(%rsp), %rcx            # x
    movsd   (%rcx,%r14,8), %xmm1     # x[j]
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm14
    
    inc     %r14
    cmp     %r12, %r14
    jl      .LW_inner
    
    # w[i] += alpha * sum
    mov     (%rsp), %rcx             # w
    movsd   (%rcx,%r13,8), %xmm0
    mulsd   %xmm15, %xmm14
    addsd   %xmm14, %xmm0
    movsd   %xmm0, (%rcx,%r13,8)
    
    inc     %r13
    cmp     %r12, %r13
    jl      .LW_outer
    
    # restore registers and return
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size gemver, .-gemver
