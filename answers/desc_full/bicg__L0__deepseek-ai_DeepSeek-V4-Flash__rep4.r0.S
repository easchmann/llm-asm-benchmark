    .text
    .globl bicg
    .type bicg, @function
bicg:
    # Arguments:
    #   rdi = m
    #   rsi = n
    #   rdx = A
    #   rcx = s
    #   r8  = q
    #   r9  = p
    #   [rsp+8]  = r (stack)

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r13          # r13 = m
    movq    %rsi, %r14          # r14 = n
    
    # Load r pointer from stack
    movq   16(%rbp), %r15       # r15 = r

    # Step 1: Initialize s array to zero
    xorl    %eax, %eax
    pxor    %xmm0, %xmm0
.Linit_s_loop:
    cmpq    %r13, %rax
    jge     .Linit_q
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Linit_s_loop

.Linit_q:
    # Step 2: Main loop over i (rows)
    xorl    %r12d, %r12d        # i = 0
.Lrow_loop:
    cmpq    %r14, %r12
    jge     .Ldone

    # q[i] = 0.0
    movsd   %xmm0, (%r8,%r12,8)

    # Process columns in chunks of 4 using SSE2
    xorl    %ebx, %ebx          # j = 0
    movq    %r12, %rax
    imulq   %r13, %rax          # rax = i*m
    leaq    (%rdx,%rax,8), %r10 # r10 = &A[i*m]
    
    # Load r[i]
    movsd   (%r15,%r12,8), %xmm7
    
.Lcol_loop:
    leaq    4(%rbx), %rcx
    cmpq    %rcx, %r13
    jl      .Lcol_remaining

    # Process 4 elements at a time
    movupd   (%r10,%rbx,8), %xmm1   # A[i*m+j] .. A[i*m+j+3] (low)
    movupd  16(%r10,%rbx,8), %xmm2  # A[i*m+j+4] .. A[i*m+j+7] (high)

    # Update s[j..j+7] += r[i] * A[...] (scalar r[i])
    movsd   %xmm7, %xmm3
    shufpd  $0, %xmm3, %xmm3
    mulpd   %xmm1, %xmm3
    movupd   (%rcx,%rbx,8), %xmm4   # load s[j..j+7]
    addpd   %xmm3, %xmm4
    movupd  %xmm4, (%rcx,%rbx,8)

    movsd   %xmm7, %xmm3
    shufpd  $0, %xmm3, %xmm3
    mulpd   %xmm2, %xmm3
    movupd  16(%rcx,%rbx,8), %xmm4
    addpd   %xmm3, %xmm4
    movupd  %xmm4, 16(%rcx,%rbx,8)

    # Update q[i] += A * p[j] (dot product of 8)
    movupd   (%r9,%rbx,8), %xmm5   # p[j..j+3]
    movupd  16(%r9,%rbx,8), %xmm6  # p[j+4..j+7]
    mulpd   %xmm1, %xmm5
    mulpd   %xmm2, %xmm6
    movsd   (%r8,%r12,8), %xmm4
    addsd   %xmm5, %xmm4
    addsd   %xmm6, %xmm4
    movsd   %xmm4, (%r8,%r12,8)

    addq    $8, %rbx
    jmp     .Lcol_loop

.Lcol_remaining:
    # Handle remaining elements (0-7)
.Lcol_rem_loop:
    cmpq    %r13, %rbx
    jge     .Lnext_row

    # Single element processing
    movsd   (%r10,%rbx,8), %xmm1   # A[i*m+j]
    mulsd   %xmm7, %xmm1           # r[i] * A[i*m+j]
    addsd   (%rcx,%rbx,8), %xmm1   # s[j] += ...
    movsd   %xmm1, (%rcx,%rbx,8)

    movsd   (%r9,%rbx,8), %xmm2    # p[j]
    mulsd   (%r10,%rbx,8), %xmm2   # A[i*m+j]*p[j]
    addsd   (%r8,%r12,8), %xmm2    # q[i] += ...
    movsd   %xmm2, (%r8,%r12,8)

    incq    %rbx
    jmp     .Lcol_rem_loop

.Lnext_row:
    incq    %r12
    jmp     .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size bicg, .-bicg
