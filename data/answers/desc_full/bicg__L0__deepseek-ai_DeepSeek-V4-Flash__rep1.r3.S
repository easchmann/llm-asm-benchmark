    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, rsp+8 = r

bicg:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r15          # m
    mov    %rsi, %r14          # n
    mov    %rdx, %rbx          # A
    mov    %rcx, %r12          # s
    mov    %r8,  %r13          # q
    mov    16(%rbp), %r10      # r

    # Initialize s[i] = 0.0 for i = 0..m-1
    xor    %eax, %eax
    test   %r15, %r15
    jle    .Linit_done
    vxorpd %xmm0, %xmm0, %xmm0
    
.Linit_loop:
    movsd  %xmm0, (%r12,%rax,8)
    inc    %rax
    cmp    %rax, %r15
    jne    .Linit_loop
.Linit_done:

    # Outer loop over n
    xor    %eax, %eax          # i = 0
    test   %r14, %r14
    jle    .Ldone

.Louter:
    # Compute i*m
    mov    %rax, %rcx
    imul   %r15, %rcx

    # Initialize q[i] = 0.0
    vxorpd %xmm5, %xmm5, %xmm5
    movsd  %xmm5, (%r13,%rax,8)

    # Load r[i]
    movsd  (%r10,%rax,8), %xmm4

    # Inner loop over j
    xor    %edx, %edx          # j = 0

.Linner:
    # A[i*m + j]
    movsd  (%rbx,%rcx,8), %xmm0
    # p[j]
    movsd  (%r9,%rdx,8), %xmm1
    # s[j]
    movsd  (%r12,%rdx,8), %xmm2

    # s[j] = s[j] + r[i] * A
    mulsd  %xmm4, %xmm0
    addsd  %xmm0, %xmm2
    movsd  %xmm2, (%r12,%rdx,8)

    # q[i] += A * p[j]
    movsd  (%rbx,%rcx,8), %xmm0  # reload A
    mulsd  %xmm1, %xmm0
    addsd  %xmm0, %xmm5

    inc    %rdx
    inc    %rcx
    cmp    %rdx, %r15
    jne    .Linner

    # Store q[i]
    movsd  %xmm5, (%r13,%rax,8)

    inc    %rax
    cmp    %rax, %r14
    jne    .Louter

.Ldone:
    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
.size bicg, .-bicg
