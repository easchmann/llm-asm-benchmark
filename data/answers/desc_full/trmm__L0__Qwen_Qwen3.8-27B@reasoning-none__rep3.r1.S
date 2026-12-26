# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Calling convention (System V x86-64):
#   %rdi = m
#   %rsi = n
#   %xmm0 = alpha
#   %rdx = A
#   %rcx = B
#
# A is m x m, unit lower triangular (row-major)
# B is m x n (row-major)
#
# For each i in [0, m):
#   For each j in [0, n):
#     For k in (i, m):
#       B[i*n+j] += A[k*m+i] * B[k*n+j]
#     B[i*n+j] *= alpha

.text
.globl trmm
.type trmm, @function

trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12     # r12 = m
    movq    %rsi, %r13     # r13 = n
    movq    %rdx, %r14     # r14 = A
    movq    %rcx, %r15     # r15 = B
    movsd   %xmm0, %xmm1   # xmm1 = alpha (save in xmm1)

    # Outer loop: i from 0 to m-1
    xorq    %rax, %rax     # rax = i = 0

.outer_loop:
    cmpq    %rax, %r12     # if i >= m, exit
    jge     .done

    # Inner loop: j from 0 to n-1
    xorq    %rcx, %rcx     # rcx = j = 0

.j_loop:
    cmpq    %rcx, %r13     # if j >= n, exit j loop
    jge     .next_i

    # Accumulator for B[i*n + j]
    # Start with B[i*n + j]
    # Compute pointer to B[i*n + j]
    movq    %rax, %r8
    imulq   %r13, %r8      # r8 = i * n
    addq    %rcx, %r8      # r8 = i*n + j
    leaq    (%r15,%r8,8), %r9
    movsd   (%r9), %xmm2   # xmm2 = B[i*n+j]

    # k loop: k from i+1 to m-1
    movq    %rax, %r10
    addq    $1, %r10       # r10 = k = i+1

.k_loop:
    cmpq    %r10, %r12     # if k >= m, exit
    jge     .k_done

    # Load A[k*m + i]
    movq    %r10, %r11
    imulq   %r12, %r11     # r11 = k * m
    addq    %rax, %r11     # r11 = k*m + i
    leaq    (%r14,%r11,8), %r11
    movsd   (%r11), %xmm3  # xmm3 = A[k*m+i]

    # Load B[k*n + j]
    movq    %r10, %r11
    imulq   %r13, %r11     # r11 = k * n
    addq    %rcx, %r11     # r11 = k*n + j
    leaq    (%r15,%r11,8), %r11
    movsd   (%r11), %xmm4  # xmm4 = B[k*n+j]

    # xmm2 += xmm3 * xmm4
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %r10
    jmp     .k_loop

.k_done:
    # Multiply by alpha
    mulsd   %xmm1, %xmm2

    # Store back to B[i*n + j]
    leaq    (%r15,%r8,8), %r9
    movsd   %xmm2, (%r9)

    incq    %rcx
    jmp     .j_loop

.next_i:
    incq    %rax
    jmp     .outer_loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmm, .-trmm

.section .note.GNU-stack,"",@progbits
