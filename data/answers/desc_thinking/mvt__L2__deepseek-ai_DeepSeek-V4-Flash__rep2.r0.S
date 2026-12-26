.globl mvt

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

.text
mvt:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp           # align stack

    movq %rdi, %r15         # n
    movq %rsi, %r12         # x1
    movq %rdx, %r13         # x2
    movq %rcx, %r14         # y_1
    movq %r8, %rbx          # y_2
    movq %r9, %rbp          # A

    xorq %r10, %r10         # i = 0
.Lloop_i:
    cmpq %r15, %r10
    jge .Ldone

    # Compute dot product for x1[i] += sum_j A[i*n+j] * y_1[j]
    vxorpd %ymm0, %ymm0, %ymm0   # accumulate for x1 (will sum partial)
    vxorpd %ymm1, %ymm1, %ymm1   # accumulate for x2 (will sum partial)

    xorq %r11, %r11             # j = 0
.Lloop_j:
    cmpq %r15, %r11
    jge .Lend_j

    # Load A[i*n+j] into ymm2 (we'll process 4 doubles at a time)
    movq %r10, %rax
    imulq %r15, %rax            # i*n
    addq %r11, %rax             # i*n + j
    leaq (%rbp,%rax,8), %rcx    # &A[i*n+j]

    # We'll take 4 elements if possible
    movq %r15, %rax
    subq %r11, %rax             # n - j
    cmpq $4, %rax
    jl .Lscalar  # if less than 4 remaining, scalar

    # vectorized part (4 doubles)
    vmovupd (%rcx), %ymm2       # A[i*n+j .. j+3]
    vmovupd (%r14,%r11,8), %ymm3 # y_1[j..j+3]
    vmovupd (%rbx,%r11,8), %ymm4 # y_2[j..j+3]
    vmulpd %ymm3, %ymm2, %ymm5  # A*y_1
    vaddpd %ymm5, %ymm0, %ymm0
    vmulpd %ymm4, %ymm2, %ymm6  # A*y_2
    vaddpd %ymm6, %ymm1, %ymm1

    addq $4, %r11
    jmp .Lloop_j

.Lscalar:
    # scalar part: handle remaining 1..3 elements
    movsd (%rcx), %xmm2
    mulsd (%r14,%r11,8), %xmm2
    addsd %xmm2, %xmm0
    movsd (%rcx), %xmm2
    mulsd (%rbx,%r11,8), %xmm2
    addsd %xmm2, %xmm1
    incq %r11
    jmp .Lloop_j

.Lend_j:
    # Sum the four lanes of ymm0 and ymm1 into scalar
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vpermilpd $1, %ymm0, %ymm7   # swap low/high
    vaddsd %xmm7, %xmm0, %xmm0   # now xmm0 contains total for x1

    vhaddpd %ymm1, %ymm1, %ymm1
    vhaddpd %ymm1, %ymm1, %ymm1
    vpermilpd $1, %ymm1, %ymm7
    vaddsd %xmm7, %xmm1, %xmm1   # xmm1 contains total for x2

    # Add to x1[i] and x2[i]
    addsd (%r12,%r10,8), %xmm0
    movsd %xmm0, (%r12,%r10,8)
    addsd (%r13,%r10,8), %xmm1
    movsd %xmm1, (%r13,%r10,8)

    incq %r10
    jmp .Lloop_i

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
