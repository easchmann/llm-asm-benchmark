# long lu(long n, double *A, long *ipiv)
#
# rdi = n, rsi = A, rdx = ipiv
#
# Computes LU factorization with partial pivoting, in place.
# Returns k+1 for first column k with zero pivot, else 0.

.text
.globl lu
.type lu, @function

lu:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    # rdi = n, rsi = A, rdx = ipiv
    mov     %rdi, %r8          # n
    mov     %rsi, %r9          # A
    mov     %rdx, %r10         # ipiv

    xor     %r11, %r11         # result code, default 0
    xor     %rbp, %rbp         # k = 0

.Lkloop:
    cmp     %r8, %rbp
    jge     .Ldone             # if k >= n, done

    # find pivot row p in [k, n-1] with max abs(A[p*n+k])
    mov     %rbp, %r12         # p = k (best row so far)
    mov     %rbp, %rax
    imul    %r8, %rax
    add     %rbp, %rax         # idx = k*n + k
    lea     (%r9,%rax,8), %rbx # addr of A[k*n+k]
    movsd   (%rbx), %xmm0
    # abs value
    movsd   .Labsmask(%rip), %xmm1
    andpd   %xmm1, %xmm0       # best = abs(A[k*n+k])

    mov     %rbp, %r13
    inc     %r13                # i = k+1
.Lfindpivot:
    cmp     %r8, %r13
    jge     .Lpivotdone
    mov     %r13, %rax
    imul    %r8, %rax
    add     %rbp, %rax          # idx = i*n + k
    lea     (%r9,%rax,8), %rcx
    movsd   (%rcx), %xmm2
    movsd   .Labsmask(%rip), %xmm1
    andpd   %xmm1, %xmm2
    ucomisd %xmm0, %xmm2
    jbe     .Lnoupdate
    movsd   %xmm2, %xmm0
    mov     %r13, %r12
.Lnoupdate:
    inc     %r13
    jmp     .Lfindpivot

.Lpivotdone:
    # store ipiv[k] = p
    mov     %r12, (%r10,%rbp,8)

    # check if best (xmm0) is zero
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm0
    jne     .Lnonzero
    # pivot is zero: set result code if not already set, skip elimination
    test    %r11, %r11
    jnz     .Lskipcol
    lea     1(%rbp), %r11
    jmp     .Lskipcol

.Lnonzero:
    # swap rows k and p if p != k
    cmp     %rbp, %r12
    je      .Lnoswap

    mov     %rbp, %rax
    imul    %r8, %rax           # rowk_offset = k*n
    lea     (%r9,%rax,8), %r14  # addr of row k

    mov     %r12, %rax
    imul    %r8, %rax           # rowp_offset = p*n
    lea     (%r9,%rax,8), %r15  # addr of row p

    xor     %rcx, %rcx          # j = 0
.Lswaploop:
    cmp     %r8, %rcx
    jge     .Lswapdone
    movsd   (%r14,%rcx,8), %xmm4
    movsd   (%r15,%rcx,8), %xmm5
    movsd   %xmm5, (%r14,%rcx,8)
    movsd   %xmm4, (%r15,%rcx,8)
    inc     %rcx
    jmp     .Lswaploop
.Lswapdone:

.Lnoswap:
    # reload pivot value A[k*n+k] (it's now the row that was pivoted in)
    mov     %rbp, %rax
    imul    %r8, %rax
    add     %rbp, %rax
    lea     (%r9,%rax,8), %rbx  # addr of A[k*n+k]
    movsd   (%rbx), %xmm0       # pivot value

    # for each row i = k+1 .. n-1:
    #   factor = A[i*n+k] / pivot
    #   A[i*n+k] = factor
    #   for j = k+1 .. n-1: A[i*n+j] -= factor * A[k*n+j]
    mov     %rbp, %r13
    inc     %r13                 # i = k+1

    mov     %rbp, %rax
    imul    %r8, %rax
    lea     (%r9,%rax,8), %r14   # addr of row k (base)

.Lrowloop:
    cmp     %r8, %r13
    jge     .Lcoldone

    mov     %r13, %rax
    imul    %r8, %rax
    lea     (%r9,%rax,8), %r15   # addr of row i (base)

    movsd   (%r15,%rbp,8), %xmm1  # A[i*n+k]
    divsd   %xmm0, %xmm1          # factor
    movsd   %xmm1, (%r15,%rbp,8)  # store factor

    # j loop from k+1 to n-1, vectorized with AVX where possible
    mov     %rbp, %rcx
    inc     %rcx                  # j = k+1

    mov     %r8, %r12
    sub     %rcx, %r12            # remaining = n - j
    cmp     $4, %r12
    jl      .Ljscalar

    vbroadcastsd %xmm1, %ymm2     # broadcast factor

.Ljvec:
    mov     %r8, %r12
    sub     %rcx, %r12
    cmp     $4, %r12
    jl      .Ljscalar

    vmovupd (%r14,%rcx,8), %ymm3   # row k [j..j+3]
    vmovupd (%r15,%rcx,8), %ymm4   # row i [j..j+3]
    vmulpd  %ymm2, %ymm3, %ymm5
    vsubpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r15,%rcx,8)
    add     $4, %rcx
    jmp     .Ljvec

.Ljscalar:
    cmp     %r8, %rcx
    jge     .Ljdone
    movsd   (%r14,%rcx,8), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   (%r15,%rcx,8), %xmm4
    subsd   %xmm3, %xmm4
    movsd   %xmm4, (%r15,%rcx,8)
    inc     %rcx
    jmp     .Ljscalar

.Ljdone:
    inc     %r13
    jmp     .Lrowloop

.Lcoldone:
.Lskipcol:
    vzeroupper
    inc     %rbp
    jmp     .Lkloop

.Ldone:
    mov     %r11, %rax

    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.section .rodata
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
