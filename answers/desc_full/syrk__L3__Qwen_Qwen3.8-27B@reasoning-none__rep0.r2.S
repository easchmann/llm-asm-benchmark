# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# x86-64 System V ABI
#
# Registers on entry:
#   %rdi = n
#   %rsi = m
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rdx = C pointer
#   %rcx = A pointer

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
    movq    %rdx, %r12      # r12 = C
    movq    %rcx, %r13      # r13 = A

    # Check if n == 0 or m == 0, return early
    testq   %r10, %r10
    je      .Ldone
    testq   %r11, %r11
    je      .Ldone

    # We'll iterate i from 0 to n-1
    movq    $0, %r14        # r14 = i
.Louter:
    cmpq    %r14, %r10
    jge     .Ldone

    # For this i, iterate j from 0 to i
    movq    $0, %r15        # r15 = j
.Lmid:
    cmpq    %r15, %r14
    jg      .Lnext_i

    # Compute dot = sum_{k=0}^{m-1} A[i][k] * A[j][k]
    # A[i] starts at A + i*m*8
    # A[j] starts at A + j*m*8

    # Pointers to rows
    movq    %r14, %r8
    imulq   %r11, %r8
    shlq    $3, %r8
    addq    %r13, %r8       # r8 = &A[i][0]

    movq    %r15, %rax
    imulq   %r11, %rax
    shlq    $3, %rax
    addq    %r13, %rax      # rax = &A[j][0]

    # Compute dot product of r8 and rax, length m (doubles)
    pxor    %xmm4, %xmm4    # accumulator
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
    # Now xmm4 = dot product
    # Multiply by alpha
    mulsd   %xmm2, %xmm4

    # Load C[i][j]
    # C[i][j] is at C + i*n*8 + j*8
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
