.globl gemm
.text
.type gemm, @function
.size gemm, .-gemm

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V ABI (Linux x86-64):
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B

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
    # xmm0 = alpha, xmm1 = beta

    xorl    %ebx, %ebx          # i = 0

.Li_loop:
    cmpq    %rbx, %r12
    jge     .Ldone

    # r10 = &C[i][0] = C + i * nj * 8
    movq    %r13, %rax
    imulq   %rbx, %rax
    leaq    (%r15, %rax, 8), %r10

    # r11 = &A[i][0] = A + i * nk * 8
    movq    %r14, %rax
    imulq   %rbx, %rax
    leaq    (%r8, %rax, 8), %r11

    # ---- Phase 1: C[i][j] *= beta, j = 0..nj-1 ----
    xorl    %ecx, %ecx
.Lbeta_loop:
    cmpq    %rcx, %r13
    jge     .Lk_phase
    movsd   (%r10, %rcx, 8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    movsd   %xmm4, (%r10, %rcx, 8)
    incq    %rcx
    jmp     .Lbeta_loop

.Lk_phase:
    # ---- Phase 2: k = 0..nk-1 ----
    xorl    %ecx, %ecx
.Lk_loop:
    cmpq    %rcx, %r14
    jge     .Lnext_i

    # xmm5 = alpha * A[i][k]
    movsd   (%r11, %rcx, 8), %xmm6
    vmulsd  %xmm0, %xmm6, %xmm5

    # rdx = &B[k][0] = B + k * nj * 8
    movq    %r13, %rax
    imulq   %rcx, %rax
    leaq    (%r9, %rax, 8), %rdx

    # j = 0..nj-1: C[i][j] += xmm5 * B[k][j]
    xorl    %esi, %esi
.Lj_loop:
    cmpq    %rsi, %r13
    jge     .Lk_next
    movsd   (%rdx, %rsi, 8), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm6
    movsd   (%r10, %rsi, 8), %xmm4
    vaddsd  %xmm6, %xmm4, %xmm4
    movsd   %xmm4, (%r10, %rsi, 8)
    incq    %rsi
    jmp     .Lj_loop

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
