# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# for i in 0..n-1:
#   for j in 0..i:
#     C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]

.globl syrk
.type syrk, @function
syrk:
    # Save args into registers that survive
    # rdi = n, rsi = m, rdx = C, rcx = A, xmm0 = alpha, xmm1 = beta
    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r8          # n
    movq    %rsi, %r9          # m
    movq    %rdx, %r10         # C
    movq    %rcx, %r11         # A

    # broadcast alpha, beta into xmm regs we keep
    movsd   %xmm0, %xmm14      # alpha scalar (low lane)
    movsd   %xmm1, %xmm15      # beta scalar (low lane)

    xorq    %r12, %r12         # i = 0

.Lrow_loop:
    cmpq    %r8, %r12
    jge     .Lend_rows

    # rowA_i = A + i*m*8
    movq    %r12, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %r13   # r13 = A[i] base

    # rowC_i = C + i*n*8
    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%r10,%rax,8), %rbp   # rbp = C[i] base

    xorq    %r14, %r14            # j = 0

.Lcol_loop:
    cmpq    %r12, %r14
    jg      .Lend_cols            # j must be <= i

    # rowA_j = A + j*m*8
    movq    %r14, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %r15   # r15 = A[j] base

    # compute dot product sum_k A[i][k]*A[j][k], k = 0..m-1
    xorq    %rcx, %rcx            # k = 0
    vxorpd  %ymm2, %ymm2, %ymm2   # accumulator vector

    movq    %r9, %rdx
    andq    $-4, %rdx             # rdx = m rounded down to multiple of 4

.Lk_loop_vec:
    cmpq    %rdx, %rcx
    jge     .Lk_loop_scalar_init

    vmovupd (%r13,%rcx,8), %ymm0
    vmovupd (%r15,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2

    addq    $4, %rcx
    jmp     .Lk_loop_vec

.Lk_loop_scalar_init:
    # horizontal sum of ymm2 into xmm3 (scalar)
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovsd  %xmm2, %xmm3, %xmm3    # xmm3 = partial sum (low lane valid)
    # actually just move low double of xmm2 to xmm3
    vmovsd  %xmm2, %xmm2, %xmm3

.Lk_loop_scalar:
    cmpq    %r9, %rcx
    jge     .Lk_loop_done

    vmovsd  (%r13,%rcx,8), %xmm0
    vmovsd  (%r15,%rcx,8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3

    incq    %rcx
    jmp     .Lk_loop_scalar

.Lk_loop_done:
    # xmm3 = dot product sum
    vmulsd  %xmm14, %xmm3, %xmm3   # alpha * sum

    # load C[i][j]
    vmovsd  (%rbp,%r14,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0   # beta * C[i][j]
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%r14,8)

    incq    %r14
    jmp     .Lcol_loop

.Lend_cols:
    incq    %r12
    jmp     .Lrow_loop

.Lend_rows:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    ret

.size syrk, .-syrk
