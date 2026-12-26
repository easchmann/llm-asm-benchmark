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
    jle     .Ldone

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
    movq    %r8,  %r15          # y_2  (save before clobbering r8)
    movq    %r9,  %rbp          # A

    # rowstride in bytes = 8*n
    leaq    (,%rbx,8), %r8

    ################################################################
    # PASS 1:  x1[i] += sum_j A[i*n + j] * y_1[j]   (row-wise)
    ################################################################
    xorq    %rax, %rax                     # i = 0

.Lp1_i:
    movsd   (%r12, %rax, 8), %xmm0         # s0 = x1[i]
    xorpd   %xmm1, %xmm1                   # s1 = 0

    # row base &A[i*n] computed with 64-bit multiply
    movq    %rax, %r9
    imulq   %rbx, %r9                      # r9 = i*n
    leaq    (%rbp, %r9, 8), %r9            # r9 = &A[i*n]

    movq    %r14, %r10                     # r10 = &y_1[j]
    movq    %rbx, %r11                     # r11 = j counter (n)

    cmpq    $2,  %r11
    jl      .Lp1_tail

.Lp1_pair:
    movsd   (%r9),    %xmm2
    mulsd   (%r10),   %xmm2
    addsd   %xmm2,    %xmm0

    movsd   8(%r9),   %xmm3
    mulsd   8(%r10),  %xmm3
    addsd   %xmm3,    %xmm1

    addq    $16, %r9
    addq    $16, %r10
    subq    $2,  %r11
    cmpq    $2,  %r11
    jge     .Lp1_pair

.Lp1_tail:
    testq   %r11, %r11
    jle     .Lp1_reduce

.Lp1_scalar:
    movsd   (%r9),    %xmm2
    mulsd   (%r10),   %xmm2
    addsd   %xmm2,    %xmm0
    addq    $8, %r9
    addq    $8, %r10
    decq    %r11
    jnz     .Lp1_scalar

.Lp1_reduce:
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r12, %rax, 8)

    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lp1_i


    ################################################################
    # PASS 2:  x2[i] += sum_j A[j*n + i] * y_2[j]   (column-wise)
    ################################################################
    xorq    %rax, %rax                     # i = 0

.Lp2_i:
    movsd   (%r13, %rax, 8), %xmm0         # s = x2[i]

    leaq    (%rbp, %rax, 8), %r9           # r9  = &A[0*n + i]  (col element of row 0)
    movq    %r15, %r10                     # r10 = &y_2[j]
    movq    %rbx, %r11                     # r11 = j counter (n)

.Lp2_scalar:
    movsd   (%r9),    %xmm2
    mulsd   (%r10),   %xmm2
    addsd   %xmm2,    %xmm0
    addq    %r8, %r9                       # next row of same column (step by 8*n bytes)
    addq    $8,  %r10
    decq    %r11
    jnz     .Lp2_scalar

    movsd   %xmm0, (%r13, %rax, 8)         # x2[i] = s
    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lp2_i

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

.Ldone:
    ret

    .size mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
