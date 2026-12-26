# syrk.S
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# SysV AMD64 calling convention:
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx  = C
#   rcx  = A
#
# Computes, for j <= i:
#   C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]

    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Keep alpha/beta safe across the computation.
    vmovapd %xmm0, %xmm14          # xmm14 = alpha
    vmovapd %xmm1, %xmm15          # xmm15 = beta

    xorq    %rbx, %rbx             # i = 0

.Louter_i:
    cmpq    %rdi, %rbx
    jge     .Lend_i

    # row_i_base = A + i*m  (element offset), address = A + (i*m)*8
    movq    %rbx, %r12
    imulq   %rsi, %r12
    leaq    (%rcx, %r12, 8), %r12  # r12 = &A[i*m]

    # end pointer for k-loop over row i: row_i_base + m*8
    leaq    (%r12, %rsi, 8), %r15

    xorq    %r13, %r13             # j = 0

.Louter_j:
    cmpq    %rbx, %r13
    jg      .Lend_j                # if j > i, stop (only lower triangle incl. diag)

    # row_j_base = A + j*m, address = A + (j*m)*8
    movq    %r13, %r14
    imulq   %rsi, %r14
    leaq    (%rcx, %r14, 8), %r14  # r14 = &A[j*m]

    movq    %r12, %rax             # pA_i = row_i_base
    movq    %r14, %r9              # pA_j = row_j_base

    vxorpd  %ymm2, %ymm2, %ymm2    # vector accumulator (4 doubles)
    vxorpd  %xmm3, %xmm3, %xmm3    # scalar remainder accumulator

.Lk_vec_loop:
    leaq    32(%rax), %r10
    cmpq    %r15, %r10
    jg      .Lk_vec_done           # not enough elements left for a full 4-wide chunk

    vmovupd (%rax), %ymm4
    vmovupd (%r9), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    addq    $32, %rax
    addq    $32, %r9
    jmp     .Lk_vec_loop

.Lk_vec_done:
.Lk_scalar_loop:
    cmpq    %r15, %rax
    jge     .Lk_scalar_done

    vmovsd  (%rax), %xmm4
    vmovsd  (%r9), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3

    addq    $8, %rax
    addq    $8, %r9
    jmp     .Lk_scalar_loop

.Lk_scalar_done:
    # Reduce ymm2 (4 doubles) + xmm3 (remainder) into a single scalar in xmm2[0]
    vextractf128 $1, %ymm2, %xmm7
    vaddpd  %xmm7, %xmm2, %xmm2     # xmm2 = low_pair + high_pair
    vhaddpd %xmm2, %xmm2, %xmm2     # xmm2[0] = sum of the two lanes
    vaddsd  %xmm3, %xmm2, %xmm2     # add scalar remainder sum

    # Address of C[i][j] = C + (i*n + j)*8
    movq    %rbx, %r10
    imulq   %rdi, %r10
    addq    %r13, %r10
    leaq    (%rdx, %r10, 8), %r11

    vmovsd  (%r11), %xmm6
    vmulsd  %xmm15, %xmm6, %xmm6    # beta * C[i][j]
    vmulsd  %xmm14, %xmm2, %xmm7    # alpha * dot
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r11)

    incq    %r13
    jmp     .Louter_j

.Lend_j:
    incq    %rbx
    jmp     .Louter_i

.Lend_i:
    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
