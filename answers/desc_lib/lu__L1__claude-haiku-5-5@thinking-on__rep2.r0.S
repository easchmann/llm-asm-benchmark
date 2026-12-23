# lu(long n, double *A, long *ipiv) -> long info
# LU factorization with partial pivoting (unblocked, row-major A).
# rdi = n, rsi = A, rdx = ipiv
#
# Register use:
#   r12 = n            r13 = A            r14 = ipiv
#   r15 = info         rbx = k            rbp = p
#   r8  = &A[k][0]     xmm7 = |.| mask    xmm0 = pivot magnitude

    .text
    .globl lu
    .type lu, @function

lu:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12                 # n
    movq %rsi, %r13                 # A
    movq %rdx, %r14                 # ipiv
    xorq %r15, %r15                 # info = 0

    movabsq $0x7fffffffffffffff, %rax
    movq %rax, %xmm7                # sign-bit clear mask for fabs

    xorq %rbx, %rbx                 # k = 0
.Lk_loop:
    cmpq %r12, %rbx
    jge .Ldone

    # r8 = &A[k][0]
    movq %r12, %rax
    imulq %rbx, %rax                # k*n
    leaq (%r13,%rax,8), %r8

    # ---- pivot search: p = first row i>=k with max |A[i][k]| ----
    movq %rbx, %rbp                 # p = k
    movsd (%r8,%rbx,8), %xmm0
    andpd %xmm7, %xmm0              # best = |A[k][k]|
    leaq 1(%rbx), %r10              # i = k+1
.Lpiv_loop:
    cmpq %r12, %r10
    jge .Lpiv_done
    movq %r10, %rax
    imulq %r12, %rax                # i*n
    addq %rbx, %rax                 # i*n + k
    movsd (%r13,%rax,8), %xmm1
    andpd %xmm7, %xmm1              # |A[i][k]|
    ucomisd %xmm0, %xmm1            # compare xmm1 with xmm0
    jbe .Lpiv_next                  # take only if xmm1 > xmm0
    movapd %xmm1, %xmm0
    movq %r10, %rbp
.Lpiv_next:
    incq %r10
    jmp .Lpiv_loop
.Lpiv_done:

    movq %rbp, (%r14,%rbx,8)        # ipiv[k] = p

    # xmm0 = |A[p][k]|; test for nonzero (NaN counts as nonzero)
    pxor %xmm3, %xmm3
    ucomisd %xmm3, %xmm0
    jp .Lnz
    je .Lzero
.Lnz:
    cmpq %rbp, %rbx
    je .Lscale_start                # no swap needed

    # swap rows k and p (all n columns)
    movq %r12, %rax
    imulq %rbp, %rax
    leaq (%r13,%rax,8), %r9         # r9 = &A[p][0]
    xorq %rcx, %rcx
.Lswap_loop:
    cmpq %r12, %rcx
    jge .Lscale_start
    movq (%r8,%rcx,8), %rax
    movq (%r9,%rcx,8), %rdx
    movq %rdx, (%r8,%rcx,8)
    movq %rax, (%r9,%rcx,8)
    incq %rcx
    jmp .Lswap_loop

    # scale: A[i][k] /= A[k][k] for i = k+1..n-1
.Lscale_start:
    movsd (%r8,%rbx,8), %xmm4       # pivot = A[k][k]
    leaq 1(%rbx), %r10
.Lscale_loop:
    cmpq %r12, %r10
    jge .Lupdate
    movq %r10, %rax
    imulq %r12, %rax
    addq %rbx, %rax
    movsd (%r13,%rax,8), %xmm1
    divsd %xmm4, %xmm1
    movsd %xmm1, (%r13,%rax,8)
    incq %r10
    jmp .Lscale_loop

    # zero pivot: record first such column in info
.Lzero:
    testq %r15, %r15
    jne .Lupdate
    leaq 1(%rbx), %r15              # info = k+1

    # trailing update: A[i][j] -= A[i][k]*A[k][j], i,j > k
.Lupdate:
    leaq 1(%rbx), %r10              # i = k+1
.Lu_i:
    cmpq %r12, %r10
    jge .Lk_next
    movq %r10, %rax
    imulq %r12, %rax
    leaq (%r13,%rax,8), %rdi        # rdi = &A[i][0]
    movsd (%rdi,%rbx,8), %xmm5      # A[i][k]
    leaq 1(%rbx), %r11              # j = k+1
.Lu_j:
    cmpq %r12, %r11
    jge .Lu_i_next
    movsd (%r8,%r11,8), %xmm6       # A[k][j]
    mulsd %xmm5, %xmm6
    movsd (%rdi,%r11,8), %xmm1      # A[i][j]
    subsd %xmm6, %xmm1
    movsd %xmm1, (%rdi,%r11,8)
    incq %r11
    jmp .Lu_j
.Lu_i_next:
    incq %r10
    jmp .Lu_i

.Lk_next:
    incq %rbx
    jmp .Lk_loop

.Ldone:
    movq %r15, %rax                 # return info

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size lu, .-lu

    .section .note.GNU-stack,"",@progbits
