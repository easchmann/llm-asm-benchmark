    .text
    .globl bicg
    .type bicg, @function

bicg:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    movq    %rdi, %r12        # r12 = m
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A base
    movq    %rcx, %r15        # r15 = s base
    movq    %r8,  %rbx        # rbx = q base

    # r pointer is at 8(%rsp) at entry; after 6 pushes (48 bytes), it's at 8+48 = 56(%rsp)
    movq    56(%rsp), %r11    # r11 = r base
    movq    %r9,  %r10        # r10 = p base

    # Initialize s to 0.0
    xorl    %eax, %eax        # i = 0
    cmpq    %r12, %rax
    je      .Ldone_init_s

.Linit_s_loop:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r15, %rax, 8)
    addq    $1, %rax
    cmpq    %r12, %rax
    jl      .Linit_s_loop

.Ldone_init_s:

    # Main outer loop over i from 0 to n-1
    xorl    %eax, %eax        # i = 0
    cmpq    %r13, %rax
    je      .Ldone_outer

.Louter_loop:
    # q[i] = 0.0
    xorpd   %xmm1, %xmm1      # xmm1 = 0.0
    movsd   %xmm1, (%rbx, %rax, 8)

    # Load r[i]
    movsd   (%r11, %rax, 8), %xmm0    # xmm0 = r_i

    # Compute base of row i in A: A + i * m * 8
    movq    %rax, %rcx
    imulq   %r12, %rcx
    shlq    $3, %rcx
    leaq    (%r14, %rcx), %r8         # r8 = base of row i in A

    # Accumulator for q[i]
    xorpd   %xmm3, %xmm3              # xmm3 = 0.0 (accumulator for q[i])

    # Inner loop over j from 0 to m-1
    xorl    %ecx, %ecx            # j = 0
    cmpq    %r12, %rcx
    je      .Lnext_outer

.Linner_loop:
    # Load A[i*m + j]
    movsd   (%r8, %rcx, 8), %xmm2    # xmm2 = A[i*m + j]

    # s[j] = s[j] + r_i * A[i*m + j]
    mulsd   %xmm0, %xmm2             # xmm2 = r_i * A[i*m + j]
    movsd   (%r15, %rcx, 8), %xmm4   # xmm4 = s[j]
    addsd   %xmm2, %xmm4             # xmm4 = s[j] + r_i * A[i*m + j]
    movsd   %xmm4, (%r15, %rcx, 8)   # store back to s[j]

    # q_i += A[i*m + j] * p[j]
    movsd   (%r10, %rcx, 8), %xmm5   # xmm5 = p[j]
    mulsd   %xmm5, %xmm2             # xmm2 = A[i*m + j] * p[j]
    addsd   %xmm2, %xmm3             # xmm3 = q_i + A[i*m + j] * p[j]

    addq    $1, %rcx                  # j++
    cmpq    %r12, %rcx
    jl      .Linner_loop

.Lnext_outer:
    # Store q[i]
    movsd   %xmm3, (%rbx, %rax, 8)

    addq    $1, %rax                    # i++
    cmpq    %r13, %rax
    jl      .Louter_loop

.Ldone_outer:

    # Epilogue
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size bicg, .-bicg
