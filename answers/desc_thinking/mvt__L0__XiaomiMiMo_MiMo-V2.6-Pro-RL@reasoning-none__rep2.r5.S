.globl mvt
.text

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# Registers:
#   r12 = n
#   r13 = x1
#   r14 = x2
#   r15 = y_1
#   rbx = y_2
#   stack(-8,rbp) = A

mvt:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbx
    # 5 pushes + rbp = 6*8 = 48 bytes; + ret addr = 56. Need 8 more for alignment.
    subq  $8, %rsp          # now rsp is aligned
    movq  %r9, -8(%rbp)     # save A

    movq  %rdi, %r12        # r12 = n
    movq  %rsi, %r13        # r13 = x1
    movq  %rdx, %r14        # r14 = x2
    movq  %rcx, %r15        # r15 = y_1
    movq  %r8,  %rbx        # rbx = y_2

    # =====================
    # Part 1: x1[i] += sum_j(A[i*n+j] * y_1[j])
    # =====================
    xorl  %r10d, %r10d         # i = 0

.Louter1:
    cmpq  %r12, %r10
    jge   .Louter1_end

    # row pointer: A + i*n*8
    movq  -8(%rbp), %rax       # A base
    movq  %r10, %rcx
    imulq %r12, %rcx           # i*n
    leaq  (%rax, %rcx, 8), %rdi  # rdi = &A[i][0]
    movq  %r15, %rsi           # rsi = y_1

    xorps %xmm0, %xmm0         # acc
    xorl  %eax, %eax           # j = 0
.Ldot1:
    cmpq  %r12, %rax
    jge   .Ldot1_done
    movsd  (%rdi, %rax, 8), %xmm1
    mulsd  (%rsi, %rax, 8), %xmm1
    addsd  %xmm1, %xmm0
    incq   %rax
    jmp   .Ldot1
.Ldot1_done:
    movsd  (%r13, %r10, 8), %xmm2
    addsd  %xmm0, %xmm2
    movsd  %xmm2, (%r13, %r10, 8)
    incq   %r10
    jmp   .Louter1

.Louter1_end:

    # =====================
    # Part 2: x2[i] += sum_j(A[j*n+i] * y_2[j])
    # =====================
    xorl  %r10d, %r10d         # i = 0

.Louter2:
    cmpq  %r12, %r10
    jge   .Louter2_end

    movq  -8(%rbp), %rax       # A base
    leaq  (%rax, %r10, 8), %rdi  # rdi = A + i*8 = &A[0][i]
    movq  %rbx, %rsi           # rsi = y_2

    # byte stride between rows = n*8
    movq  %r12, %r8
    shlq  $3, %r8              # r8 = n*8

    xorps %xmm0, %xmm0         # acc
    xorl  %eax, %eax           # j*stride byte offset = 0
    xorl  %edx, %edx           # j = 0
.Ldot2:
    cmpq  %r12, %rdx
    jge   .Ldot2_done
    # address = rdi + j*(n*8) = rdi + rax
    movsd  (%rdi, %rax), %xmm1
    mulsd  (%rsi, %rdx, 8), %xmm1
    addsd  %xmm1, %xmm0
    addq   %r8, %rax           # advance byte offset by n*8
    incq   %rdx
    jmp   .Ldot2
.Ldot2_done:
    movsd  (%r14, %r10, 8), %xmm2
    addsd  %xmm0, %xmm2
    movsd  %xmm2, (%r14, %r10, 8)
    incq   %r10
    jmp   .Louter2

.Louter2_end:
    addq  $8, %rsp
    popq  %rbx
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    ret
