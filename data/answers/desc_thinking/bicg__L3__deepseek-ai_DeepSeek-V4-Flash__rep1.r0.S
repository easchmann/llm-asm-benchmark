    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, stack: r = 8(%rbp)

bicg:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp           # align stack

    # Save arguments in callee-saved registers
    movq %rdi, %r12         # m
    movq %rsi, %r13         # n
    movq %rdx, %r14         # A
    movq %rcx, %r15         # s
    movq %r8, %rbx          # q
    movq %r9, %r10          # p
    movq 16(%rbp), %r11     # r

    # Zero out s and q arrays initially
    xorps %xmm0, %xmm0
    movq %r15, %rax
    movq %r12, %rcx
    rep stosq                # zero s (m elements, use 8-byte stores since s is double*)
    movq %rbx, %rax
    movq %r13, %rcx
    rep stosq                # zero q (n elements)

    # Compute s[i] = sum_j A[j*m + i] * r[j]   (transpose multiply)
    xorq %rdi, %rdi         # i = 0
.Lloop_s_i:
    cmpq %r12, %rdi
    jge .Lend_s
    xorps %xmm1, %xmm1      # sum = 0
    xorq %rsi, %rsi         # j = 0
.Lloop_s_j:
    cmpq %r13, %rsi
    jge .Lstore_s
    # A[j*m + i]
    movq %rsi, %rax
    imulq %r12, %rax
    addq %rdi, %rax
    leaq (%r14,%rax,8), %rax
    movsd (%rax), %xmm2     # A[j*m + i]
    movsd (%r11,%rsi,8), %xmm3  # r[j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    incq %rsi
    jmp .Lloop_s_j
.Lstore_s:
    movsd %xmm1, (%r15,%rdi,8)
    incq %rdi
    jmp .Lloop_s_i
.Lend_s:

    # Compute q[i] = sum_j A[i*m + j] * p[j]
    xorq %rdi, %rdi         # i = 0
.Lloop_q_i:
    cmpq %r13, %rdi
    jge .Lend_q
    xorps %xmm1, %xmm1
    xorq %rsi, %rsi         # j = 0
.Lloop_q_j:
    cmpq %r12, %rsi
    jge .Lstore_q
    # A[i*m + j]
    movq %rdi, %rax
    imulq %r12, %rax
    addq %rsi, %rax
    leaq (%r14,%rax,8), %rax
    movsd (%rax), %xmm2     # A[i*m + j]
    movsd (%r10,%rsi,8), %xmm3  # p[j]
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    incq %rsi
    jmp .Lloop_q_j
.Lstore_q:
    movsd %xmm1, (%rbx,%rdi,8)
    incq %rdi
    jmp .Lloop_q_i
.Lend_q:

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size bicg, .-bicg
