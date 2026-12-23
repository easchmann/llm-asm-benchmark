# long cholesky(long n, double *A)
# n = rdi, A = rsi
#
# System V AMD64 calling convention.
# Computes in-place Cholesky decomposition of lower triangle.
# Returns 0 on success, j+1 on failure (1-based column index).

.globl cholesky
.text
.type cholesky,@function

cholesky:
    # rdi = n, rsi = A
    testq   %rdi, %rdi
    jle     .Lret_zero        # n <= 0, nothing to do (n is at least 1 per spec, but guard anyway)

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %rbx         # rbx = n
    movq    %rsi, %r12         # r12 = A

    xorq    %r13, %r13         # r13 = j = 0

.Lj_loop:
    cmpq    %rbx, %r13
    jge     .Lsuccess

    # compute row offset for row j: j*n
    movq    %r13, %r14
    imulq   %rbx, %r14         # r14 = j*n
    # addr of A[j*n+j] = A + (j*n+j)*8
    leaq    (%r14, %r13), %rax # rax = j*n + j
    leaq    (%r12, %rax, 8), %r15  # r15 = &A[j*n+j]  (base for row j)

    movsd   (%r15), %xmm0      # d = A[j*n+j]

    # inner loop: k = 0..j-1 : d -= A[j*n+k]^2
    xorq    %rcx, %rcx         # k = 0
    leaq    (%r12, %r14, 8), %r8   # r8 = &A[j*n+0]  (row j base)

.Lk_loop1:
    cmpq    %r13, %rcx
    jge     .Lk_loop1_done

    # process up to 4 doubles at a time if possible, but keep simple scalar for correctness
    movsd   (%r8, %rcx, 8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk_loop1

.Lk_loop1_done:
    # check d > 0.0
    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm0
    jbe     .Lfail

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r15)      # A[j*n+j] = d

    # i loop: i = j+1 .. n-1
    leaq    1(%r13), %r9       # r9 = i = j+1

.Li_loop:
    cmpq    %rbx, %r9
    jge     .Lnext_j

    # row i offset: i*n
    movq    %r9, %r10
    imulq   %rbx, %r10         # r10 = i*n
    leaq    (%r12, %r10, 8), %r11  # r11 = &A[i*n+0] row i base

    movsd   (%r11, %r13, 8), %xmm3   # s = A[i*n+j]

    xorq    %rcx, %rcx         # k = 0
.Lk_loop2:
    cmpq    %r13, %rcx
    jge     .Lk_loop2_done

    movsd   (%r11, %rcx, 8), %xmm1   # A[i*n+k]
    movsd   (%r8, %rcx, 8), %xmm4    # A[j*n+k]
    mulsd   %xmm4, %xmm1
    subsd   %xmm1, %xmm3
    incq    %rcx
    jmp     .Lk_loop2

.Lk_loop2_done:
    divsd   %xmm0, %xmm3       # s = s / d
    movsd   %xmm3, (%r11, %r13, 8)  # A[i*n+j] = s

    incq    %r9
    jmp     .Li_loop

.Lnext_j:
    incq    %r13
    jmp     .Lj_loop

.Lsuccess:
    xorq    %rax, %rax
    jmp     .Ldone

.Lfail:
    leaq    1(%r13), %rax      # return j+1

.Ldone:
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Lret_zero:
    xorq    %rax, %rax
    ret

.size cholesky, .-cholesky
