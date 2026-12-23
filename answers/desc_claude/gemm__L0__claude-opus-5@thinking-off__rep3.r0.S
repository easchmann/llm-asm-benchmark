    .text
    .globl gemm
    .type   gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
# rcx = C, r8 = A, r9 = B
#
# A: ni x nk, B: nk x nj, C: ni x nj, all row-major.
#
# for i: { C[i][*] *= beta;  for k: for j: C[i][j] += alpha*A[i][k]*B[k][j] }

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm14          # alpha x4
    vbroadcastsd %xmm1, %ymm15          # beta  x4

    movq    %rsi, %r10
    shlq    $3, %r10                    # r10 = nj*8 : C and B row stride
    movq    %rdx, %r11
    shlq    $3, %r11                    # r11 = nk*8 : A row stride

    movq    %rcx, %r12                  # r12 = &C[i][0]
    movq    %r8,  %r13                  # r13 = &A[i][0]
    movq    %rdi, %r14                  # r14 = rows remaining

# ================= loop over i =================
.Li_loop:

# ---- C[i][j] *= beta for all j ----
    movq    %r12, %rax
    movq    %rsi, %rbx

    cmpq    $16, %rbx
    jl      .Lbeta_4_pre
.Lbeta_16:
    vmulpd  0(%rax),   %ymm15, %ymm0
    vmulpd  32(%rax),  %ymm15, %ymm1
    vmulpd  64(%rax),  %ymm15, %ymm2
    vmulpd  96(%rax),  %ymm15, %ymm3
    vmovupd %ymm0, 0(%rax)
    vmovupd %ymm1, 32(%rax)
    vmovupd %ymm2, 64(%rax)
    vmovupd %ymm3, 96(%rax)
    addq    $128, %rax
    subq    $16, %rbx
    cmpq    $16, %rbx
    jge     .Lbeta_16

.Lbeta_4_pre:
    cmpq    $4, %rbx
    jl      .Lbeta_1_pre
.Lbeta_4:
    vmulpd  0(%rax), %ymm15, %ymm0
    vmovupd %ymm0, 0(%rax)
    addq    $32, %rax
    subq    $4, %rbx
    cmpq    $4, %rbx
    jge     .Lbeta_4

.Lbeta_1_pre:
    testq   %rbx, %rbx
    jle     .Lk_setup
.Lbeta_1:
    vmulsd  0(%rax), %xmm15, %xmm0
    vmovsd  %xmm0, 0(%rax)
    addq    $8, %rax
    decq    %rbx
    jnz     .Lbeta_1

# ---- loop over k ----
.Lk_setup:
    testq   %rdx, %rdx
    jle     .Li_next

    movq    %r9,  %r15                  # r15 = &B[k][0]
    movq    %r13, %rcx                  # rcx = &A[i][k]
    movq    %rdx, %rbx                  # k remaining

.Lk_loop:
    vbroadcastsd (%rcx), %ymm13
    vmulpd  %ymm14, %ymm13, %ymm13      # s = alpha * A[i][k]

    movq    %r12, %rax                  # &C[i][j]
    movq    %r15, %r8                   # &B[k][j]
    movq    %rsi, %rdi                  # j remaining

    cmpq    $16, %rdi
    jl      .Lj_4_pre
.Lj_16:
    vmulpd  0(%r8),   %ymm13, %ymm0
    vmulpd  32(%r8),  %ymm13, %ymm1
    vmulpd  64(%r8),  %ymm13, %ymm2
    vmulpd  96(%r8),  %ymm13, %ymm3
    vaddpd  0(%rax),  %ymm0,  %ymm0
    vaddpd  32(%rax), %ymm1,  %ymm1
    vaddpd  64(%rax), %ymm2,  %ymm2
    vaddpd  96(%rax), %ymm3,  %ymm3
    vmovupd %ymm0, 0(%rax)
    vmovupd %ymm1, 32(%rax)
    vmovupd %ymm2, 64(%rax)
    vmovupd %ymm3, 96(%rax)
    addq    $128, %rax
    addq    $128, %r8
    subq    $16, %rdi
    cmpq    $16, %rdi
    jge     .Lj_16

.Lj_4_pre:
    cmpq    $4, %rdi
    jl      .Lj_1_pre
.Lj_4:
    vmulpd  0(%r8),  %ymm13, %ymm0
    vaddpd  0(%rax), %ymm0,  %ymm0
    vmovupd %ymm0, 0(%rax)
    addq    $32, %rax
    addq    $32, %r8
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .Lj_4

.Lj_1_pre:
    testq   %rdi, %rdi
    jle     .Lk_next
.Lj_1:
    vmulsd  0(%r8),  %xmm13, %xmm0
    vaddsd  0(%rax), %xmm0,  %xmm0
    vmovsd  %xmm0, 0(%rax)
    addq    $8, %rax
    addq    $8, %r8
    decq    %rdi
    jnz     .Lj_1

.Lk_next:
    addq    %r10, %r15                  # next row of B
    addq    $8, %rcx                    # next element of A row
    decq    %rbx
    jnz     .Lk_loop

.Li_next:
    addq    %r10, %r12                  # next row of C
    addq    %r11, %r13                  # next row of A
    decq    %r14
    jnz     .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
