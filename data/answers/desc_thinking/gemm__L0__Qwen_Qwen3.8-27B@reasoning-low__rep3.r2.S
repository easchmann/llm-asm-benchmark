.globl gemm
.text
.type gemm, @function
.size gemm, .-gemm

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V ABI:
#   rdi = ni, rsi = nj, rdx = nk
#   rcx = C, r8 = A, r9 = B
#   xmm0 = alpha, xmm1 = beta

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = ni
    movq    %rsi, %r13          # r13 = nj
    movq    %rdx, %r14          # r14 = nk
    movq    %rcx, %r15          # r15 = C
    # r8 = A, r9 = B

    vbroadcastsd  %xmm0, %ymm2   # ymm2 = alpha (all 4 lanes)
    vbroadcastsd  %xmm1, %ymm3   # ymm3 = beta  (all 4 lanes)

    xorl    %ebx, %ebx          # i = 0

.Li_loop:
    cmpq    %rbx, %r12
    jge     .Ldone

    # C_row_base = C + i * nj * 8
    movq    %r13, %rax
    salq    $3, %rax
    imulq   %rbx, %rax
    addq    %r15, %rax
    movq    %rax, %r10

    # A_row_base = A + i * nk * 8
    movq    %r14, %rax
    salq    $3, %rax
    imulq   %rbx, %rax
    addq    %r8, %rax
    movq    %rax, %r11

    # ---- Phase 1: C_row[j] *= beta ----
    movq    %r10, %rax
    movq    %r13, %rcx
    andq    $3, %rcx            # rcx = nj & 3
    movq    %r13, %rdx
    sarq    $2, %rdx            # rdx = nj >> 2

.Lbeta_vec:
    testq   %rdx, %rdx
    je      .Lbeta_rem
    vmovupd (%rax), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rax)
    addq    $32, %rax
    decq    %rdx
    jmp     .Lbeta_vec

.Lbeta_rem:
    testq   %rcx, %rcx
    je      .Lk_loop
.Lbeta_rem_loop:
    vmovsd  (%rax), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax)
    addq    $8, %rax
    decq    %rcx
    testq   %rcx, %rcx
    jne     .Lbeta_rem_loop

    # ---- Phase 2: for each k, C_row[j] += alpha * A[i*nk+k] * B[k*nj+j] ----
    xorl    %ecx, %ecx          # k = 0

.Lk_loop:
    cmpq    %rcx, %r14
    jge     .Lnext_i

    # ymm5 = alpha * A[i*nk + k] (broadcast)
    lea     (%r11, %rcx, 8), %rax
    vmovsd  (%rax), %xmm5
    vbroadcastsd  %xmm5, %ymm5
    vmulpd  %ymm2, %ymm5, %ymm5

    # B_row_base = B + k * nj * 8
    movq    %r13, %rdx
    salq    $3, %rdx
    imulq   %rcx, %rdx
    addq    %r9, %rdx

    # Inner j loop
    movq    %r10, %rax
    movq    %r13, %rsi
    andq    $3, %rsi            # rsi = nj & 3
    movq    %r13, %rdi
    sarq    $2, %rdi            # rdi = nj >> 2

.Lj_vec:
    testq   %rdi, %rdi
    je      .Lj_rem
    vmovupd (%rdx), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm6
    vmovupd (%rax), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rax)
    addq    $32, %rax
    addq    $32, %rdx
    decq    %rdi
    jmp     .Lj_vec

.Lj_rem:
    testq   %rsi, %rsi
    je      .Lk_next
.Lj_rem_loop:
    vmovsd  (%rdx), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6
    vmovsd  (%rax), %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%rax)
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rsi
    testq   %rsi, %rsi
    jne     .Lj_rem_loop

.Lk_next:
    incq    %rcx
    jmp     .Lk_loop

.Lnext_i:
    incq    %rbx
    jmp     .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
