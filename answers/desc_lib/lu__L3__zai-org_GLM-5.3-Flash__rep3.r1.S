# long lu(long n, double *A, long *ipiv)
#
# LU factorisation with partial pivoting, in place.
# A is n x n, row major: A[i][j] = A[i*n + j].
# ipiv[k] receives the pivot row chosen for column k.
# Returns k+1 for the first column whose largest entry was zero, else 0.
#
# GNU assembler, AT&T syntax, System V x86-64.
# Uses AVX (vgetmant-free) 256-bit where safe: vfmadd* requires FMA3, which is
# NOT assumed here; only SSE2 (movsd/movupd/ucomisd/divsd/mulpd/subpd/andpd)
# plus base integer ops are used, no AVX-512.

    .text
    .p2align 4
    .globl  lu
    .type   lu, @function
lu:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14

    mov     %rdi, %r12              # r12 = n
    mov     %rsi, %r13              # r13 = A (base pointer)
    mov     %rdx, %r14              # r14 = ipiv
    movq    $-1, %rbx               # rbx = column index of first zero pivot (-1 = none)
    xorl    %ebp, %ebp              # rbp = k = 0

.Louter:
    cmp     %r12, %rbp
    jge     .Ldone                  # k >= n: all columns done

    # abs mask: clear sign bit of each 64-bit lane
    pcmpeqd %xmm2, %xmm2
    psrlq   $1, %xmm2

    # ------------------------------------------------------------------
    # Find pivot row p in [k, n-1] with largest |A[p][k]| (first on ties)
    # ------------------------------------------------------------------
    mov     %rbp, %rax
    imul    %r12, %rax              # rax = k*n
    add     %rbp, %rax              # rax = k*n + k
    movsd   (%r13,%rax,8), %xmm0    # best = A[k][k]
    andpd   %xmm2, %xmm0            # |best|
    mov     %rbp, %r9               # p = k
    lea     1(%rbp), %r8            # i = k + 1
.Lfind:
    cmp     %r12, %r8
    jge     .Lfind_done             # i >= n: search finished
    mov     %r8, %r10
    imul    %r12, %r10              # r10 = i*n
    add     %rbp, %r10              # r10 = i*n + k
    movsd   (%r13,%r10,8), %xmm1
    andpd   %xmm2, %xmm1            # |A[i][k]|
    ucomisd %xmm0, %xmm1
    jbe     .Lfind_next             # |A[i][k]| <= best: keep earlier row
    movsd   %xmm1, %xmm0            # new best
    mov     %r8, %r9                # p = i
.Lfind_next:
    inc     %r8
    jmp     .Lfind
.Lfind_done:
    mov     %r9, (%r14,%rbp,8)      # ipiv[k] = p

    # ------------------------------------------------------------------
    # Swap rows k and p over their full length n
    # ------------------------------------------------------------------
    cmp     %rbp, %r9
    je      .Lnoswap                # p == k: nothing to swap
    mov     %rbp, %rax
    imul    %r12, %rax
    shl     $3, %rax
    add     %r13, %rax              # rax = &A[k*n]
    mov     %r9, %r10
    imul    %r12, %r10
    shl     $3, %r10
    add     %r13, %r10              # r10 = &A[p*n]
    mov     %r12, %rcx              # count = n
.Lswap:
    movsd   (%rax), %xmm0
    movsd   (%r10), %xmm1
    movsd   %xmm1, (%rax)
    movsd   %xmm0, (%r10)
    add     $8, %rax
    add     $8, %r10
    dec     %rcx
    jnz     .Lswap
.Lnoswap:

    # ------------------------------------------------------------------
    # Check pivot A[k][k] for zero
    # ------------------------------------------------------------------
    mov     %rbp, %rax
    imul    %r12, %rax              # rax = k*n
    add     %rbp, %rax              # rax = k*n + k
    movsd   (%r13,%rax,8), %xmm3    # xmm3 = pivot value
    pxor    %xmm4, %xmm4
    ucomisd %xmm4, %xmm3
    jne     .Lnonzero               # ZF=0: pivot ordered and nonzero
    # Zero (or unordered) pivot: no division/elimination for this column
    cmpq    $-1, %rbx
    jne     .Lnextk
    mov     %rbp, %rbx              # remember first zero-pivot column
    jmp     .Lnextk

.Lnonzero:
    # ------------------------------------------------------------------
    # Set up elimination constants for this column
    # ------------------------------------------------------------------
    lea     1(%rbp), %rdx
    shl     $3, %rdx                # rdx = (k+1)*8 (offset of first column right of k)
    mov     %rbp, %rdi
    imul    %r12, %rdi              # k*n
    add     %rbp, %rdi
    inc     %rdi
    shl     $3, %rdi
    add     %r13, %rdi              # rdi = &A[k*n + k + 1] (row k, right of diagonal)
    mov     %r12, %r9
    dec     %r9
    sub     %rbp, %r9               # r9 = n - k - 1 (elements to update per row)

    # ------------------------------------------------------------------
    # Divide entries below the diagonal in column k by the pivot
    # ------------------------------------------------------------------
    lea     1(%rbp), %r8            # r8 = i = k + 1
.Ldiv:
    cmp     %r12, %r8
    jge     .Ldiv_done              # i >= n
    mov     %r8, %r10
    imul    %r12, %r10              # i*n
    add     %rbp, %r10              # i*n + k
    movsd   (%r13,%r10,8), %xmm1
    divsd   %xmm3, %xmm1            # A[i][k] /= A[k][k]
    movsd   %xmm1, (%r13,%r10,8)
    inc     %r8
    jmp     .Ldiv
.Ldiv_done:

    # ------------------------------------------------------------------
    # For each row i > k: A[i][j] -= f * A[k][j] for j = k+1 .. n-1,
    # where f = A[i][k] (already divided by the pivot). Restart the row
    # counter at k+1 for the elimination pass.
    # ------------------------------------------------------------------
    lea     1(%rbp), %r8            # r8 = i = k + 1 (restart for elimination)
.Lelim_row:
    cmp     %r12, %r8
    jge     .Lnextk                 # i >= n: column finished
    mov     %r8, %r10
    imul    %r12, %r10              # r10 = i*n
    mov     %r10, %rax
    add     %rbp, %rax              # i*n + k
    movsd   (%r13,%rax,8), %xmm5    # f = A[i*n + k]
    unpcklpd %xmm5, %xmm5           # broadcast f to both lanes
    lea     (%r13,%r10,8), %rcx     # rcx = &A[i*n]
    add     %rdx, %rcx              # rcx = &A[i*n + k + 1]
    mov     %rdi, %r11              # r11 = &A[k*n + k + 1]
    mov     %r9, %rsi               # rsi = m = n - k - 1
.Lelim_vec:
    cmp     $2, %rsi
    jl      .Lelim_rem
    movupd  (%rcx), %xmm0
    movupd  (%r11), %xmm1
    mulpd   %xmm5, %xmm1            # f * row k
    subpd   %xmm1, %xmm0
    movupd  %xmm0, (%rcx)
    add     $16, %rcx
    add     $16, %r11
    sub     $2, %rsi
    jmp     .Lelim_vec
.Lelim_rem:
    test    %rsi, %rsi
    jz      .Lelim_next
    movsd   (%rcx), %xmm0
    mulsd   %xmm5, %xmm0            # f * A[k][j]
    subsd   (%r11), %xmm0
    movsd   %xmm0, (%rcx)
.Lelim_next:
    inc     %r8
    jmp     .Lelim_row

.Lnextk:
    inc     %rbp
    jmp     .Louter

.Ldone:
    cmpq    $-1, %rbx
    je      .Lret0
    lea     1(%rbx), %rax           # return firstZero + 1
    jmp     .Lret
.Lret0:
    xor     %eax, %eax              # return 0
.Lret:
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   lu, .-lu
