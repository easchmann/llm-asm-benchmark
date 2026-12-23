.text
.globl gemver
gemver:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    # rdi = n, rsi = alpha, rdx = beta, rcx = A, r8 = u1, r9 = v1
    # stack args: u2 = 8(%rbp), v2 = 16(%rbp), w = 24(%rbp), x = 32(%rbp), y = 40(%rbp), z = 48(%rbp)
    mov     8(%rbp), %r10   # u2
    mov     16(%rbp), %r11  # v2
    mov     24(%rbp), %r12  # w
    mov     32(%rbp), %r13  # x
    mov     40(%rbp), %r14  # y
    mov     48(%rbp), %r15  # z

    mov     %rdi, %r8
    mov     %rdi, %r9
    shl     $3, %r8         # n*8 bytes per row
    mov     %r8, %r9        # row stride in bytes

    # Convert alpha and beta to packed doubles
    vcvtsi2sd %eax, %xmm0, %xmm0  # (unused, we'll just use scalar alpha/beta)
    movsd   %xmm0, %xmm8    # alpha
    movsd   %xmm1, %xmm9    # beta

    # ---- First loop: update A ----
    mov     %rdi, %rbp      # n
    mov     %rcx, %rbx      # A pointer
    mov     %r8, %rcx       # stride
    
    xor     %r12d, %r12d    # i = 0
.L_A_outer:
    movddup (%r8), %xmm0    # u1[i] broadcast
    movddup (%r10), %xmm1   # u2[i] broadcast
    
    xor     %r13d, %r13d    # j = 0
    mov     %rbx, %r14      # row pointer = A + i*n
.L_A_inner:
    movupd  0(%r14), %xmm2  # A[i*n+j]
    movupd  16(%r14), %xmm3 # A[i*n+j+2]
    
    movupd  (%r9), %xmm4    # v1[j]
    movupd  16(%r9), %xmm5  # v1[j+2]
    movupd  (%r11), %xmm6   # v2[j]
    movupd  16(%r11), %xmm7 # v2[j+2]
    
    mulpd   %xmm0, %xmm4
    mulpd   %xmm0, %xmm5
    mulpd   %xmm1, %xmm6
    mulpd   %xmm1, %xmm7
    
    addpd   %xmm4, %xmm2
    addpd   %xmm6, %xmm2
    addpd   %xmm5, %xmm3
    addpd   %xmm7, %xmm3
    
    movupd  %xmm2, 0(%r14)
    movupd  %xmm3, 16(%r14)
    
    add     $32, %r14
    add     $32, %r9
    add     $32, %r11
    add     $4, %r13
    cmp     %rdi, %r13d
    jl      .L_A_inner
    
    # Handle last element if n is odd
    test    $1, %edi
    jz      1f
    movsd   (%r14), %xmm2
    movsd   (%r9), %xmm4
    movsd   (%r11), %xmm6
    mulsd   %xmm0, %xmm4
    mulsd   %xmm1, %xmm6
    addsd   %xmm4, %xmm2
    addsd   %xmm6, %xmm2
    movsd   %xmm2, (%r14)
1:
    add     %r8, %rbx      # next row of A
    add     $8, %r8        # next u1 element
    add     $8, %r10       # next u2 element
    inc     %r12
    cmp     %rbp, %r12
    jl      .L_A_outer
    
    # Reset pointers for second loop
    mov     32(%rbp), %r13  # x
    mov     40(%rbp), %r14  # y

    # ---- Second loop: x[i] += beta * sum_j A[j*n+i] * y[j] ----
    xor     %r12d, %r12d    # i = 0
.L_x_outer:
    movsd   (%r13), %xmm0   # x[i]
    addsd   (%r15), %xmm0   # + z[i] (we'll do z here to combine)
    xor     %ebp, %ebp      # j = 0
    mov     %rcx, %rbx      # row stride for A
    pxor    %xmm1, %xmm1    # accumulator
    
    mov     %rcx, %r8       # save stride
    mov     %rdi, %rcx      # n
    
    mov     %rcx, %r9       # copy n
    shl     $3, %r9         # n*8
    mov     %r9, %r10       # column offset
    
.L_x_inner:
    movsd   (%r14,%rbp,8), %xmm2    # y[j]
    movsd   (%rcx,%r10,1), %xmm3    # A[j*n+i]  (row= j, col=i)
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    inc     %rbp
    add     %r9, %r10        # next row offset
    cmp     %rdi, %rbp
    jl      .L_x_inner
    
    mulsd   %xmm9, %xmm1     # * beta
    addsd   %xmm1, %xmm0     # + accumulator
    movsd   %xmm0, (%r13,%r12,8)  # store x[i]
    
    add     $8, %r13
    inc     %r12
    cmp     %rdi, %r12
    jl      .L_x_outer

    # ---- Third loop: w[i] = w[i] + alpha * sum_j A[i*n+j] * x[j] ----
    mov     24(%rbp), %r12  # w
    mov     32(%rbp), %r13  # x
    
    xor     %r12d, %r12d    # i = 0
.L_w_outer:
    movsd   (%r12), %xmm0   # w[i]
    xor     %ebp, %ebp      # j = 0
    pxor    %xmm1, %xmm1    # accumulator
    
    mov     %rcx, %r8       # save A pointer
    mov     %rdi, %r9       # n
    shl     $3, %r9         # n*8
    
    mov     %r8, %r10       # row base = A + i*n
    imul    %r9, %r10, %r10
    
.L_w_inner:
    movsd   (%r13,%rbp,8), %xmm2    # x[j]
    movsd   (%r10,%rbp,8), %xmm3    # A[i*n+j]
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    inc     %rbp
    cmp     %rdi, %rbp
    jl      .L_w_inner
    
    mulsd   %xmm8, %xmm1     # * alpha
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r12,%r12,8)  # store w[i]
    
    add     $8, %r12
    inc     %r12d
    cmp     %rdi, %r12d
    jl      .L_w_outer

    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
