.text
.globl bicg
bicg:
    # rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, r10=r
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r8,  %rbp
    movq    %r9,  %rbx

    # Zero s
    xorps   %xmm0, %xmm0
    leaq    0(%r15), %rax
    movq    %r12, %rcx
    testq   %rcx, %rcx
    jle     1f
2:
    movsd   %xmm0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jne     2b
1:

    # i = 0
    testq   %r13, %r13
    jle     3f
    xorq    %rax, %rax
4:
    # i is in rax
    # A_row = A + i*m
    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    0(%r14,%rcx,8), %rcx   # rcx = &A[i*m]

    # q[i] = 0
    leaq    0(%rbp,%rax,8), %rdx   # rdx = &q[i]
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%rdx)

    # r[i]
    leaq    0(%r10,%rax,8), %r8    # r8 = &r[i]
    movsd   (%r8), %xmm0           # xmm0 = r[i]

    # j = 0
    xorq    %r8, %r8
5:
    # A_val = A_row[j]
    leaq    0(%rcx,%r8,8), %r9     # r9 = &A[i*m+j]
    movsd   (%r9), %xmm1           # xmm1 = A_val

    # s[j] += r[i] * A_val
    movsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2           # xmm2 = A_val * r[i]
    leaq    0(%r15,%r8,8), %r9     # r9 = &s[j]
    movsd   (%r9), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r9)

    # q[i] += A_val * p[j]
    leaq    0(%rbx,%r8,8), %r9     # r9 = &p[j]
    movsd   (%r9), %xmm2
    mulsd   %xmm1, %xmm2           # xmm2 = A_val * p[j]
    movsd   (%rdx), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rdx)

    incq    %r8
    cmpq    %r12, %r8
    jne     5b

    incq    %rax
    cmpq    %r13, %rax
    jne     4b
3:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
