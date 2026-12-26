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
    movq    16(%rbp), %r15      # r15 = r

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

    # Compute base pointers for this row
    movq    %r12, %rax
    imulq   %r13, %rax          # rax = i*m
    leaq    (%rdx,%rax,8), %r10 # r10 = &A[i*m]
    leaq    (%r8,%r12,8), %r11  # r11 = &q[i]
    
    # Load r[i]
    movsd   (%r15,%r12,8), %xmm7

    # Process columns in chunks of 4 (SSE2 packed doubles)
    xorl    %ebx, %ebx          # j = 0
    pxor    %xmm8, %xmm8        # accumulator for q[i] dot product
.Lcol_loop:
    leaq    4(%rbx), %rax
    cmpq    %rax, %r13
    jl      .Lcol_remaining

    # Process 4 elements at a time
    movupd   (%r10,%rbx,8), %xmm1   # A[i*m+j] .. A[i*m+j+3]
    movupd   (%r9,%rbx,8), %xmm2    # p[j] .. p[j+3]

    # Update s[j..j+3] += r[i] * A[...]
    movsd   %xmm7, %xmm3
    shufpd  $0, %xmm3, %xmm3
    mulpd   %xmm1, %xmm3
    movupd   (%rcx,%rbx,8), %xmm4   # load s[j..j+3]
    addpd   %xmm3, %xmm4
    movupd  %xmm4, (%rcx,%rbx,8)

    # Update q[i] accumulator: add A * p (4 elements)
    mulpd   %xmm2, %xmm1           # A*p for 4 elements
    addpd   %xmm1, %xmm8           # accumulate in xmm8

    addq    $4, %rbx
    jmp     .Lcol_loop

.Lcol_remaining:
    # Handle remaining elements (0-3)
.Lcol_rem_loop:
    cmpq    %r13, %rbx
    jge     .Lfinish_q

    # Single element processing
    movsd   (%r10,%rbx,8), %xmm1   # A[i*m+j]
    mulsd   %xmm7, %xmm1           # r[i] * A[i*m+j]
    addsd   (%rcx,%rbx,8), %xmm1   # s[j] += ...
    movsd   %xmm1, (%rcx,%rbx,8)

    movsd   (%r9,%rbx,8), %xmm2    # p[j]
    mulsd   (%r10,%rbx,8), %xmm2   # A[i*m+j]*p[j]
    addsd   %xmm8, %xmm2           # add to accumulator
    movsd   %xmm2, %xmm8

    incq    %rbx
    jmp     .Lcol_rem_loop

.Lfinish_q:
    # Sum the accumulator in xmm8 to get q[i]
    movapd  %xmm8, %xmm1
    unpckhpd %xmm8, %xmm1         # move upper to lower
    addsd   %xmm1, %xmm8          # xmm8[0] = sum of all 4
    movsd   %xmm8, (%r11)         # store q[i]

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
