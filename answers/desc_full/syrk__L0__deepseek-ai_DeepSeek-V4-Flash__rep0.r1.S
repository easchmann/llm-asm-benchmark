.globl syrk
.text

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

syrk:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12        # n
    movq %rsi, %r13        # m
    movsd %xmm0, -8(%rbp)  # alpha
    movsd %xmm1, -16(%rbp) # beta
    movq %rdx, %r14        # C
    movq %rcx, %r15        # A

    xorq %r8, %r8          # i = 0
.Li_loop:
    cmpq %r12, %r8
    jge .Ldone

    # r9 = &C[i*n]
    movq %r8, %rax
    imulq %r12, %rax
    leaq (%r14,%rax,8), %r9

    # Scale C[i][j] for j = 0..i
    xorq %r10, %r10        # j = 0
.Lj_scale:
    cmpq %r8, %r10
    jg .Lk_loop_start      # if j > i, done scaling

    movsd (%r9,%r10,8), %xmm2
    mulsd -16(%rbp), %xmm2
    movsd %xmm2, (%r9,%r10,8)

    incq %r10
    jmp .Lj_scale

.Lk_loop_start:
    # k = 0
    xorq %r11, %r11
.Lk_loop:
    cmpq %r13, %r11
    jge .Lnext_i

    # Load alpha * A[i*m + k]
    movq %r13, %rax
    imulq %r8, %rax        # i*m
    addq %r11, %rax        # i*m + k
    movsd (%r15,%rax,8), %xmm2
    mulsd -8(%rbp), %xmm2  # xmm2 = alpha*A[i*m+k]

    # j = 0
    xorq %r10, %r10
.Lj2:
    cmpq %r8, %r10
    jg .Lnext_k            # j > i, next k

    # A[j*m+k]
    movq %r13, %rax
    imulq %r10, %rax
    addq %r11, %rax
    movsd (%r15,%rax,8), %xmm3
    mulsd %xmm2, %xmm3     # term = alpha*A[i][k]*A[j][k]

    # C[i][j] += term
    movsd (%r9,%r10,8), %xmm4
    addsd %xmm3, %xmm4
    movsd %xmm4, (%r9,%r10,8)

    incq %r10
    jmp .Lj2

.Lnext_k:
    incq %r11
    jmp .Lk_loop

.Lnext_i:
    incq %r8
    jmp .Li_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
