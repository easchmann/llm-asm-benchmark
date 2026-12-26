.text
.globl syrk
.type syrk, @function

syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = m
    movsd   %xmm0, %xmm10   # save alpha in xmm10
    movsd   %xmm1, %xmm11   # save beta in xmm11

    # %rdx = C pointer (4th arg)
    # %rcx = A pointer (5th arg)

    # Outer loop: i from 0 to n-1
    xorq    %r14, %r14        # r14 = i

.Louter:
    cmpq    %r12, %r14
    jge     .Lend_outer

    # For this i, process j from 0 to i
    xorq    %r15, %r15        # r15 = j

.Linner:
    cmpq    %r14, %r15
    jg      .Lnext_i

    # Compute dot product of A[i*m .. i*m+m-1] and A[j*m .. j*m+m-1]
    xorps   %xmm2, %xmm2      # sum = 0

    # Compute base offsets in bytes
    imulq   %r13, %r14, %r8   # r8 = i * m
    shlq    $3, %r8           # r8 = i * m * 8
    imulq   %r13, %r15, %r9   # r9 = j * m
    shlq    $3, %r9           # r9 = j * m * 8

    # Pointers to start of rows i and j in A
    leaq    (%rcx,%r8), %r8   # r8 = &A[i][0]
    leaq    (%rcx,%r9), %r9   # r9 = &A[j][0]

    # k loop
    xorl    %ecx, %ecx        # ecx = k

.Lk_loop:
    cmpl    %r13d, %ecx
    jge     .Lk_done

    # Load A[i][k] and A[j][k]
    movsd   8*(%r8,%rcx,1), %xmm3
    movsd   8*(%r9,%rcx,1), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rcx
    jmp     .Lk_loop

.Lk_done:
    # xmm2 = dot product
    # C[i*n + j] = alpha * xmm2 + beta * C[i*n + j]
    imulq   %r12, %r14, %r8   # r8 = i * n
    addq    %r15, %r8         # r8 = i*n + j
    shlq    $3, %r8           # r8 = (i*n + j) * 8

    # Load C[i*n+j]
    movsd   (%rdx,%r8), %xmm3

    # Compute alpha * dot + beta * C
    mulsd   %xmm10, %xmm2       # alpha * dot
    mulsd   %xmm11, %xmm3       # beta * C
    addsd   %xmm3, %xmm2       # alpha*dot + beta*C

    # Store back
    movsd   %xmm2, (%rdx,%r8)

    # Next j
    incq    %r15
    jmp     .Linner

.Lnext_i:
    incq    %r14
    jmp     .Louter

.Lend_outer:
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
