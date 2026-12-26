.text
.globl bicg
.type bicg, @function

bicg:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r16
    pushq   %r17
    pushq   %rbx

    movq    %rdi, %r10        # r10 = m
    movq    %rsi, %r11        # r11 = n
    movq    %rdx, %r12        # r12 = A base
    movq    %rcx, %r13        # r13 = s base
    movq    %r8,  %r14        # r14 = q base
    movq    %r9,  %r15        # r15 = p base

    # r pointer is at 8(%rsp) at entry; after 8 pushes (64 bytes), it's at 8+64 = 72(%rsp)
    movq    72(%rsp), %r16    # r16 = r base

    # Initialize s to 0.0
    xorl    %eax, %eax        # i = 0
    cmpq    %r10, %rax
    je      .Ldone_init_s

.Linit_s_loop:
    movsd   $0.0, (%r13, %rax, 8)
    addq    $1, %rax
    cmpq    %r10, %rax
    jl      .Linit_s_loop

.Ldone_init_s:

    # Main outer loop over i from 0 to n-1
    xorl    %eax, %eax        # i = 0
    cmpq    %r11, %rax
    je      .Ldone_outer

.Louter_loop:
    # q[i] = 0.0
    xorpd   %xmm1, %xmm1      # xmm1 = 0.0
    movsd   %xmm1, (%r14, %rax, 8)

    # Load r[i]
    movsd   (%r16, %rax, 8), %xmm0    # xmm0 = r_i

    # Compute base of row i in A: A + i * m * 8
    movq    %rax, %rcx
    imulq   %r10, %rcx
    shlq    $3, %rcx
    leaq    (%r12, %rcx), %rbx        # rbx = base of row i in A

    # Inner loop over j from 0 to m-1
    xorl    %ecx, %ecx            # j = 0
    cmpq    %r10, %rcx
    je      .Lnext_outer

.Linner_loop:
    # Load A[i*m + j]
    movsd   (%rbx, %rcx, 8), %xmm2    # xmm2 = A[i*m + j]

    # s[j] = s[j] + r_i * A[i*m + j]
    mulsd   %xmm0, %xmm2               # xmm2 = r_i * A[i*m + j]
    movsd   (%r13, %rcx, 8), %xmm3    # xmm3 = s[j]
    addsd   %xmm2, %xmm3               # xmm3 = s[j] + r_i * A[i*m + j]
    movsd   %xmm3, (%r13, %rcx, 8)    # store back to s[j]

    # q[i] = q[i] + A[i*m + j] * p[j]
    movsd   (%r15, %rcx, 8), %xmm4    # xmm4 = p[j]
    movsd   (%rbx, %rcx, 8), %xmm5    # xmm5 = A[i*m + j]
    mulsd   %xmm4, %xmm5               # xmm5 = A[i*m + j] * p[j]

    # Load current q[i], add, store
    movsd   (%r14, %rax, 8), %xmm6    # xmm6 = q[i]
    addsd   %xmm5, %xmm6               # xmm6 = q[i] + A[i*m + j] * p[j]
    movsd   %xmm6, (%r14, %rax, 8)    # store back to q[i]

    addq    $1, %rcx                    # j++
    cmpq    %r10, %rcx
    jl      .Linner_loop

.Lnext_outer:
    addq    $1, %rax                    # i++
    cmpq    %r11, %rax
    jl      .Louter_loop

.Ldone_outer:

    # Epilogue
    popq    %rbx
    popq    %r17
    popq    %r16
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.size bicg, .-bicg
