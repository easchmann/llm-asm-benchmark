/*
 * void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
 *
 * Arguments (System V):
 *   %rdi = m
 *   %rsi = n
 *   %rdx = A
 *   %rcx = s
 *   %r8  = q
 *   %r9  = p
 *   %r10 = r
 */

    .text
    .globl bicg
bicg:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        # r12 = m
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A
    movq    %rcx, %r15        # r15 = s
    movq    %r8,  %rbp        # rbp = q
    movq    %r9,  %rbx        # rbx = p
    movq    %r10, %r11        # r11 = r

    # Zero out s[0..m-1]
    xorps   %xmm0, %xmm0      # xmm0 = 0.0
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

    # Main loop over i = 0..n-1
    testq   %r13, %r13
    jle     3f
    xorq    %rax, %rax
4:
    # i is in %rax
    # Compute pointer to A[i*m]
    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    0(%r14,%rcx,8), %rcx   # rcx = &A[i*m]

    # Zero q[i]
    leaq    0(%rbp,%rax,8), %rdx   # rdx = &q[i]
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%rdx)

    # Load r[i]
    leaq    0(%r11,%rax,8), %r8    # r8 = &r[i]
    movsd   (%r8), %xmm0           # xmm0 = r[i]

    # Inner loop over j = 0..m-1
    xorq    %r8, %r8
5:
    # Load A[i*m + j]
    leaq    0(%rcx,%r8,8), %r9     # r9 = &A[i*m+j]
    movsd   (%r9), %xmm1           # xmm1 = A[i*m+j]

    # s[j] += r[i] * A[i*m+j]
    movsd   %xmm1, %xmm2
    mulsd   %xmm0, %xmm2           # xmm2 = A[i*m+j] * r[i]
    leaq    0(%r15,%r8,8), %r9     # r9 = &s[j]
    movsd   (%r9), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r9)

    # q[i] += A[i*m+j] * p[j]
    leaq    0(%rbx,%r8,8), %r9     # r9 = &p[j]
    movsd   (%r9), %xmm2
    mulsd   %xmm1, %xmm2           # xmm2 = A[i*m+j] * p[j]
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
