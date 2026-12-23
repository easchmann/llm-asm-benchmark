    .text
    .globl syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
syrk:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp              # align stack

    # Save parameters in non-volatile registers
    movq    %rdi, %r15            # n
    movq    %rsi, %r14            # m
    movsd   %xmm0, -8(%rbp)       # save alpha
    movsd   %xmm1, -16(%rbp)      # save beta
    movq    %rdx, %r13            # C
    movq    %rcx, %r12            # A

    # Loop over i = 0 to n-1
    xorq    %r10, %r10            # i = 0
.Li_loop:
    cmpq    %r15, %r10
    jge     .Ldone

    # r11 = j loop: j = 0 to i
    xorq    %r11, %r11            # j = 0
.Lj_loop:
    cmpq    %r10, %r11
    jg      .Lnext_i

    # Compute C[i][j] = beta * C[i][j] + alpha * sum_k A[i][k] * A[j][k]
    # rbp-8: alpha, rbp-16: beta

    movq    %r10, %rax            # i
    imulq   %r15, %rax            # i * n
    addq    %r11, %rax            # + j -> index for C[i][j]
    leaq    (%r13,%rax,8), %rbx   # address of C[i][j]

    # A[i][k] address: A + (i*m + k)*8
    movq    %r10, %rax
    imulq   %r14, %rax            # i*m
    leaq    (%r12,%rax,8), %rcx   # A[i][0]

    # A[j][k] address: A + (j*m + k)*8
    movq    %r11, %rax
    imulq   %r14, %rax            # j*m
    leaq    (%r12,%rax,8), %rdx   # A[j][0]

    # Initialize accumulator vector (4 doubles) to zero
    vxorpd  %ymm2, %ymm2, %ymm2   # acc = 0

    # k = 0
    xorq    %r8, %r8              # k

    # Handle k in chunks of 4 (unrolled by 4 for AVX2)
    movq    %r14, %rax
    andq    $~3, %rax             # rax = m - (m % 4)
    testq   %rax, %rax
    jz      .Lk_rem

.Lk_loop:
    # Load 4 doubles from A[i][k] and A[j][k]
    vmovupd (%rcx,%r8,8), %ymm3
    vmovupd (%rdx,%r8,8), %ymm4
    vfmadd231pd %ymm3, %ymm4, %ymm2   # acc += A[i][k] * A[j][k]

    addq    $4, %r8
    cmpq    %rax, %r8
    jl      .Lk_loop

    # Reduce accumulator (horizontal sum)
    vhaddpd %ymm2, %ymm2, %ymm2
    vperm2f128 $1, %ymm2, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovsd  %xmm2, -24(%rbp)      # save partial sum (lower 8 bytes)

.Lk_rem:
    # Process remaining k (0..3 elements)
    cmpq    %r14, %r8
    jge     .Lfinish_k

.Lk_rem_loop:
    movsd   (%rcx,%r8,8), %xmm3
    movsd   (%rdx,%r8,8), %xmm4
    mulsd   %xmm4, %xmm3
    addsd   -24(%rbp), %xmm3
    movsd   %xmm3, -24(%rbp)
    incq    %r8
    cmpq    %r14, %r8
    jl      .Lk_rem_loop

.Lfinish_k:
    # acc = -24(%rbp) is the dot product
    movsd   -24(%rbp), %xmm2      # sum

    # Load C[i][j]
    movsd   (%rbx), %xmm3

    # beta * C[i][j]
    movsd   -16(%rbp), %xmm4
    mulsd   %xmm4, %xmm3

    # alpha * sum
    movsd   -8(%rbp), %xmm5
    mulsd   %xmm5, %xmm2

    # add
    addsd   %xmm3, %xmm2

    # store to C[i][j]
    movsd   %xmm2, (%rbx)

    # next j
    incq    %r11
    jmp     .Lj_loop

.Lnext_i:
    incq    %r10
    jmp     .Li_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
