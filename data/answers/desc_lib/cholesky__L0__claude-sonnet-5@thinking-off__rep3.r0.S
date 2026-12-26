# long cholesky(long n, double *A)
# rdi = n, rsi = A
#
# Computes in-place Cholesky decomposition of A (n x n, row-major).
# Returns 0 on success, or j+1 if the leading j+1 submatrix is not
# positive definite (pivot <= 0).

    .text
    .globl cholesky
    .type cholesky, @function

cholesky:
    # Save args
    testq   %rdi, %rdi
    jle     .Lret_zero        # n <= 0 (not expected per spec, but safe)

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r15        # r15 = n
    movq    %rsi, %r14        # r14 = A

    xorq    %rbx, %rbx        # rbx = j = 0

.Lj_loop:
    cmpq    %r15, %rbx
    jge     .Lsuccess

    # d = A[j*n + j]
    movq    %rbx, %rax
    imulq   %r15, %rax
    addq    %rbx, %rax        # rax = j*n + j
    movq    %rax, %r12        # r12 = index of A[j][j]
    movsd   (%r14,%r12,8), %xmm0   # xmm0 = d

    # base row offset for row j: rowj = j*n
    movq    %rbx, %r13
    imulq   %r15, %r13        # r13 = j*n

    xorq    %rcx, %rcx        # k = 0
.Lk_loop1:
    cmpq    %rbx, %rcx
    jge     .Lk_done1
    movq    %r13, %rdx
    addq    %rcx, %rdx        # rdx = j*n + k
    movsd   (%r14,%rdx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk_loop1
.Lk_done1:

    # if (!(d > 0.0)) return j+1
    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm0
    jbe     .Lfail            # d <= 0  -> fail (handles NaN too since comisd unordered sets CF+ZF... need care)

    # check for NaN explicitly: ucomisd sets flags such that unordered -> CF=1,ZF=1,PF=1
    # comisd above: if d is NaN, comparison is unordered; jbe (ZF or CF) triggers on unordered too, so NaN handled as fail. Good.

    sqrtsd  %xmm0, %xmm0       # d = sqrt(d)
    movsd   %xmm0, (%r14,%r12,8)   # A[j*n+j] = d

    # inner loop i = j+1 .. n-1
    leaq    1(%rbx), %rax
    movq    %rax, %r9         # r9 = i

.Li_loop:
    cmpq    %r15, %r9
    jge     .Lj_next

    # rowi = i*n
    movq    %r9, %r10
    imulq   %r15, %r10        # r10 = i*n

    # s = A[i*n + j]
    movq    %r10, %r11
    addq    %rbx, %r11        # r11 = i*n + j
    movsd   (%r14,%r11,8), %xmm3   # xmm3 = s

    xorq    %rcx, %rcx        # k = 0
.Lk_loop2:
    cmpq    %rbx, %rcx
    jge     .Lk_done2
    movq    %r10, %rdx
    addq    %rcx, %rdx        # rdx = i*n + k
    movsd   (%r14,%rdx,8), %xmm4
    movq    %r13, %rax
    addq    %rcx, %rax        # rax = j*n + k
    movsd   (%r14,%rax,8), %xmm5
    mulsd   %xmm5, %xmm4
    subsd   %xmm4, %xmm3
    incq    %rcx
    jmp     .Lk_loop2
.Lk_done2:

    divsd   %xmm0, %xmm3       # s / d
    movsd   %xmm3, (%r14,%r11,8)

    incq    %r9
    jmp     .Li_loop

.Lj_next:
    incq    %rbx
    jmp     .Lj_loop

.Lsuccess:
    xorq    %rax, %rax
    jmp     .Lrestore

.Lfail:
    leaq    1(%rbx), %rax

.Lrestore:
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
