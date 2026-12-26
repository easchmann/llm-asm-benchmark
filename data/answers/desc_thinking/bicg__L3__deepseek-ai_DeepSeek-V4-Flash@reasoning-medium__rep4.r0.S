    .text
    .globl bicg
# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# A is n x m row-major.
# s = A^T * r   (m elements)
# q = A * p     (n elements)

bicg:
    # prologue
    pushq %rbp
    movq %rsp, %rbp

    # save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # arguments
    movq %rdi, %r13          # r13 = m
    movq %rsi, %r14          # r14 = n
    movq %rdx, %r12          # r12 = A (will be current row pointer)
    movq %rcx, %r15          # r15 = s
    movq %r8, %rbx           # rbx = q
    movq %r9, %r10           # r10 = p
    movq 16(%rbp), %r11      # r11 = r

    # zero s[0..m-1]
    xorl %ecx, %ecx          # i = 0
    movq $0, %rax            # 0.0 as double
.Lzero_s:
    cmpq %r13, %rcx
    jge .Lzero_done
    movq %rax, (%r15,%rcx,8)
    incq %rcx
    jmp .Lzero_s
.Lzero_done:

    # outer loop over rows j = 0..n-1
    xorl %r8d, %r8d          # j = 0
.Lrow_loop:
    cmpq %r14, %r8
    jge .Ldone

    # rj = r[j]
    movsd (%r11,%r8,8), %xmm2

    # q[j] = 0.0
    xorpd %xmm0, %xmm0       # sum = 0.0

    # inner loop over columns i = 0..m-1
    xorl %ecx, %ecx          # i = 0
.Linner_loop:
    cmpq %r13, %rcx
    jge .Linner_done

    # a = A[j*m + i] = (%r12 + i*8)
    movsd (%r12,%rcx,8), %xmm1   # xmm1 = a
    movsd (%r10,%rcx,8), %xmm3   # xmm3 = p[i]

    # q[j] += a * p[i]
    movapd %xmm1, %xmm5
    mulsd %xmm3, %xmm5           # xmm5 = a * p[i]
    addsd %xmm5, %xmm0           # accumulate

    # s[i] += a * rj
    movsd (%r15,%rcx,8), %xmm4   # xmm4 = s[i]
    mulsd %xmm2, %xmm1           # xmm1 = a * rj
    addsd %xmm1, %xmm4           # xmm4 = s[i] + a*rj
    movsd %xmm4, (%r15,%rcx,8)   # s[i] = ...

    incq %rcx
    jmp .Linner_loop
.Linner_done:

    # q[j] = sum
    movsd %xmm0, (%rbx,%r8,8)

    # advance row pointer: A += m * 8
    movq %r13, %rax
    shlq $3, %rax
    addq %rax, %r12

    incq %r8
    jmp .Lrow_loop
.Ldone:

    # epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
