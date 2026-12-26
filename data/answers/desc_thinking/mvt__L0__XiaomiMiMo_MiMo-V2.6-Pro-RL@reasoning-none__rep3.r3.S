    .text
    .globl mvt
    .type mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A);
#
# System V AMD64 ABI:
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

mvt:
    testq   %rdi, %rdi
    jle     .Lepilogue

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx          # n
    movq    %rsi, %r12          # x1
    movq    %rdx, %r13          # x2
    movq    %rcx, %r14          # y_1
    movq    %r8,  %r15          # y_2
    movq    %r9,  %rbp          # A

    # Row stride in bytes = n*8 (used by pass 2)
    imulq   $8, %rbx, %r8


    ################################################################
    # PASS 1:  x1[i] += sum_j A[i*n + j] * y_1[j]    (row-wise)
    ################################################################
    xorq    %rax, %rax                     # i = 0

.Lp1_i:
    vmovsd  (%r12, %rax, 8), %xmm0         # s = x1[i]

    imulq   %rbx, %rax, %r9
    leaq    (%rbp, %r9, 8), %r9            # r9  = &A[i*n]
    movq    %r14, %r10                     # r10 = &y_1[j]
    movq    %rbx, %r11                     # r11 = j counter

    cmpq    $4, %r11
    jl      .Lp1_tail

.Lp1_vec:
    vmovupd (%r9),  %ymm1                  # A[i][j..j+3]
    vmovupd (%r10), %ymm2                  # y_1[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm3

    # horizontal reduction of ymm3 -> scalar sum in xmm3[0]
    vextractf128  $1, %ymm3, %xmm1         # xmm1 = (a2, a3, 0, 0)
    vaddpd        %xmm1, %xmm3, %xmm3      # xmm3 = (a0+a2, a1+a3, 0, 0)
    vunpckhpd     %xmm3, %xmm3, %xmm1      # xmm1[0] = a1+a3
    vaddsd        %xmm1, %xmm3, %xmm3      # xmm3[0] = sum of 4
    vaddsd        %xmm3, %xmm0, %xmm0      # s += sum

    addq    $32, %r9
    addq    $32, %r10
    subq    $4,  %r11
    cmpq    $4,  %r11
    jge     .Lp1_vec

.Lp1_tail:
    testq   %r11, %r11
    jle     .Lp1_done

.Lp1_scal:
    vmovsd  (%r9),  %xmm1
    vmulsd  (%r10), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %r9
    addq    $8, %r10
    decq    %r11
    jnz     .Lp1_scal

.Lp1_done:
    vmovsd  %xmm0, (%r12, %rax, 8)         # x1[i] = s
    incq    %rax
    cmpq    %rbx, %rax
    jne     .Lp1_i


    ################################################################
    # PASS 2:  x2[i] += sum_j A[j*n + i] * y_2[j]   (column-wise)
    ################################################################
    xorq    %rax, %rax                     # i = 0

.Lp2_i:
    vmovsd  (%r13, %rax, 8), %xmm0         # s = x2[i]

    leaq    (%rbp, %rax, 8), %r9           # r9  = &A[0*n + i]  (column base)
    movq    %r15, %r10                     # r10 = &y_2[j]
    movq    %rbx, %r11                     # r11 = j counter

.Lp2_scal:
    vmovsd  (%r9), %xmm1
    vmulsd  (%r10), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    %r8,  %r9                      # next row of the same column
    addq    $8,   %r10
    decq    %r11
    jnz     .Lp2_scal

    vmovsd  %xmm0, (%r13, %rax, 8)         # x2[i] = s
    incq    %rax
    cmpq    %rbx, %rax
    jne     .Lp2_i

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

.Lepilogue:
    ret

    .size mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
