# long lu(long n, double *A, long *ipiv)
#
# rdi = n
# rsi = A
# rdx = ipiv
#
# Computes LU factorization with partial pivoting, in place.
# Returns k+1 for first column k with zero pivot, else 0.

.globl lu
.text

lu:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    # rdi = n, rsi = A, rdx = ipiv
    movq    %rdi, %r15        # n
    movq    %rsi, %r14        # A
    movq    %rdx, %r13        # ipiv
    xor     %r12, %r12        # result (0 by default)

    xor     %rbx, %rbx        # k = 0

.kloop:
    cmp     %r15, %rbx
    jge     .done

    # Find pivot: row p in [k, n) maximizing |A[i*n+k]|
    movq    %rbx, %rbp        # p = k (best row so far)
    # load A[k*n+k] into xmm0, take abs
    movq    %rbx, %rax
    imulq   %r15, %rax
    addq    %rbx, %rax
    leaq    (%r14,%rax,8), %rcx   # addr of A[k*n+k]
    movsd   (%rcx), %xmm0
    movq    $0x7FFFFFFFFFFFFFFF, %rdx
    movq    %rdx, %xmm1
    andpd   %xmm1, %xmm0        # xmm0 = |A[k][k]|  best value so far

    # i = k+1
    leaq    1(%rbx), %r8
.pivloop:
    cmp     %r15, %r8
    jge     .pivdone
    movq    %r8, %rax
    imulq   %r15, %rax
    addq    %rbx, %rax
    leaq    (%r14,%rax,8), %rcx
    movsd   (%rcx), %xmm2
    andpd   %xmm1, %xmm2        # abs value
    comisd  %xmm0, %xmm2
    jbe     .pivnext
    movsd   %xmm2, %xmm0
    movq    %r8, %rbp
.pivnext:
    incq    %r8
    jmp     .pivloop
.pivdone:

    # store ipiv[k] = p
    movq    %rbp, (%r13,%rbx,8)

    # check if pivot value (xmm0) == 0.0
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm0
    jne     .nonzero_pivot

    # zero pivot: record result if not already recorded
    test    %r12, %r12
    jnz     .skip_record
    leaq    1(%rbx), %r12
.skip_record:
    jmp     .after_elim   # skip swap and elimination entirely

.nonzero_pivot:
    # swap rows k and p (full length n), if p != k
    cmp     %rbx, %rbp
    je      .no_swap

    # row k address: A + k*n*8
    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %r8      # row k ptr
    movq    %rbp, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %r9      # row p ptr

    xor     %rcx, %rcx              # j = 0
.swaploop:
    cmp     %r15, %rcx
    jge     .swapdone
    movsd   (%r8,%rcx,8), %xmm4
    movsd   (%r9,%rcx,8), %xmm5
    movsd   %xmm5, (%r8,%rcx,8)
    movsd   %xmm4, (%r9,%rcx,8)
    incq    %rcx
    jmp     .swaploop
.swapdone:
.no_swap:

    # Elimination
    # row k address
    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %r8      # row k ptr
    leaq    (%r8,%rbx,8), %r9       # addr of A[k][k] (pivot)
    movsd   (%r9), %xmm0            # pivot value

    leaq    1(%rbx), %r10           # i = k+1
.elimrow:
    cmp     %r15, %r10
    jge     .elimdone

    movq    %r10, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %r11     # row i ptr
    leaq    (%r11,%rbx,8), %rcx     # addr A[i][k]
    movsd   (%rcx), %xmm1           # A[i][k]
    divsd   %xmm0, %xmm1            # factor = A[i][k] / pivot
    movsd   %xmm1, (%rcx)           # store factor into A[i][k]

    # for j = k+1 to n-1: A[i][j] -= factor * A[k][j]
    leaq    1(%rbx), %rdx           # j = k+1
.elimcol:
    cmp     %r15, %rdx
    jge     .elimcoldone
    movsd   (%r8,%rdx,8), %xmm2     # A[k][j]
    mulsd   %xmm1, %xmm2            # factor * A[k][j]
    movsd   (%r11,%rdx,8), %xmm3    # A[i][j]
    subsd   %xmm2, %xmm3
    movsd   %xmm3, (%r11,%rdx,8)
    incq    %rdx
    jmp     .elimcol
.elimcoldone:

    incq    %r10
    jmp     .elimrow
.elimdone:

.after_elim:
    incq    %rbx
    jmp     .kloop

.done:
    movq    %r12, %rax

    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
