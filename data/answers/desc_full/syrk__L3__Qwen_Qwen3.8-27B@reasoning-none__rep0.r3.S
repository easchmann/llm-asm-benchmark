# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# x86-64 System V ABI
#
# Computes: C = beta * C + alpha * A * A^T (lower triangle only)
# C is n x n, A is n x m, both row-major.
# Only lower triangle of C (j <= i) is updated.

    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # Save arguments
    movq    %rdi, %r10      # r10 = n
    movq    %rsi, %r11      # r11 = m
    movsd   %xmm0, %xmm2    # xmm2 = alpha
    movsd   %xmm1, %xmm3    # xmm3 = beta
    movq    %rdx, %r12      # r12 = C pointer
    movq    %rcx, %r13      # r13 = A pointer

    # Check if n == 0 or m == 0, return early
    testq   %r10, %r10
    je      .Ldone
    testq   %r11, %r11
    je      .Ldone

    # Outer loop: i from 0 to n-1
    movq    $0, %r14        # r14 = i
.Louter:
    cmpq    %r14, %r10
    jge     .Ldone

    # Compute offset for row i of A: i * m * 8
    movq    %r14, %r8
    imulq   %r11, %r8
    shlq    $3, %r8
    addq    %r13, %r8       # r8 = &A[i][0]

    # Inner loop: j from 0 to i (lower triangle including diagonal)
    movq    $0, %r15        # r15 = j
.Lmid:
    cmpq    %r15, %r14
    jg      .Lnext_i

    # Compute offset for row j of A: j * m * 8
    movq    %r15, %rax
    imulq   %r11, %rax
    shlq    $3, %rax
    addq    %r13, %rax      # rax = &A[j][0]

    # Compute dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    pxor    %xmm4, %xmm4    # accumulator for dot product
    xorl    %ecx, %ecx      # k counter

.Ldot:
    cmpq    %r11, %rcx
    jge     .Ldotdone

    # Load A[i][k] and A[j][k]
    movsd   (%r8, %rcx, 8), %xmm6
    movsd   (%rax, %rcx, 8), %xmm7
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm4

    incq    %rcx
    jmp     .Ldot

.Ldotdone:
    # xmm4 = dot product
    # Multiply by alpha
    mulsd   %xmm2, %xmm4

    # Compute C[i][j] = beta * C[i][j] + alpha * dot
    # C[i][j] is at C + (i * n + j) * 8
    movq    %r14, %r8
    imulq   %r10, %r8
    addq    %r15, %r8
    shlq    $3, %r8
    addq    %r12, %r8       # r8 = &C[i][j]

    movsd   (%r8), %xmm6
    mulsd   %xmm3, %xmm6    # beta * C[i][j]
    addsd   %xmm4, %xmm6    # + alpha * dot
    movsd   %xmm6, (%r8)

    # Next j
    incq    %r15
    jmp     .Lmid

.Lnext_i:
    incq    %r14
    jmp     .Louter

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size syrk, .-syrk
