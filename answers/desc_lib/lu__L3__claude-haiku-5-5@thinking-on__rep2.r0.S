# LU factorisation with partial pivoting, in place.
# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A (row-major n x n), rdx = ipiv
# Returns k+1 for the first column whose pivot is zero, or 0.

        .text
        .globl  lu
        .type   lu, @function

lu:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r12              # r12 = n
        mov     %rsi, %r13              # r13 = A
        mov     %rdx, %r14              # r14 = ipiv
        xor     %ebx, %ebx              # rbx = info (0 = no zero pivot)
        xor     %r15d, %r15d            # r15 = k

        pcmpeqd %xmm7, %xmm7
        psrlq   $1, %xmm7               # xmm7 = 0x7fff...ffff (abs mask)

.Lcol:
        cmp     %r12, %r15
        jge     .Ldone

        mov     %r15, %rax
        imul    %r12, %rax              # rax = k*n
        lea     (%r13,%rax,8), %r8      # r8 = &A[k][0]

        mov     %r12, %rcx
        shl     $3, %rcx                # rcx = row stride in bytes

        # ---- pivot search over rows k..n-1 in column k ----
        mov     %r15, %rbp              # p = k
        lea     (%r8,%r15,8), %r11      # r11 = &A[k][k]
        movsd   (%r11), %xmm0
        andpd   %xmm7, %xmm0            # maxv = |A[k][k]|
        lea     1(%r15), %r10           # i = k+1
.Lsearch:
        cmp     %r12, %r10
        jge     .Lsearched
        add     %rcx, %r11              # r11 = &A[i][k]
        movsd   (%r11), %xmm1
        andpd   %xmm7, %xmm1            # |A[i][k]|
        ucomisd %xmm0, %xmm1
        jbe     .Lnext                  # take only strictly larger values
        movapd  %xmm1, %xmm0
        mov     %r10, %rbp
.Lnext:
        inc     %r10
        jmp     .Lsearch
.Lsearched:
        mov     %rbp, (%r14,%r15,8)     # ipiv[k] = p

        # ---- zero pivot check ----
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jp      .Lnz
        jne     .Lnz
        # maxv == 0: nothing to swap (p == k), nothing to divide
        test    %rbx, %rbx
        jnz     .Lcolnext
        lea     1(%r15), %rbx           # info = k+1 (first zero column)
        jmp     .Lcolnext

.Lnz:
        # ---- swap rows k and p over full length ----
        cmp     %r15, %rbp
        je      .Lnoswap
        mov     %rbp, %rax
        imul    %r12, %rax
        lea     (%r13,%rax,8), %r9      # r9 = &A[p][0]
        xor     %r10d, %r10d
.Lswap:
        movsd   (%r8,%r10,8), %xmm1
        movsd   (%r9,%r10,8), %xmm2
        movsd   %xmm2, (%r8,%r10,8)
        movsd   %xmm1, (%r9,%r10,8)
        inc     %r10
        cmp     %r12, %r10
        jl      .Lswap
.Lnoswap:
        # ---- divide below-diagonal entries and eliminate ----
        movsd   (%r8,%r15,8), %xmm6     # pivot = A[k][k]
        lea     1(%r15), %r10           # i = k+1
        lea     (%r8,%rcx,1), %r9       # r9 = &A[k+1][0]
.Lrow:
        cmp     %r12, %r10
        jge     .Lcolnext
        movsd   (%r9,%r15,8), %xmm1     # A[i][k]
        divsd   %xmm6, %xmm1            # l = A[i][k] / pivot
        movsd   %xmm1, (%r9,%r15,8)     # store multiplier
        lea     1(%r15), %r11           # j = k+1
.Linner:
        cmp     %r12, %r11
        jge     .Linnerdone
        movsd   (%r8,%r11,8), %xmm2     # A[k][j]
        mulsd   %xmm1, %xmm2            # l * A[k][j]
        movsd   (%r9,%r11,8), %xmm3     # A[i][j]
        subsd   %xmm2, %xmm3
        movsd   %xmm3, (%r9,%r11,8)
        inc     %r11
        jmp     .Linner
.Linnerdone:
        add     %rcx, %r9
        inc     %r10
        jmp     .Lrow

.Lcolnext:
        inc     %r15
        jmp     .Lcol

.Ldone:
        mov     %rbx, %rax

        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   lu, .-lu

        .section .note.GNU-stack,"",@progbits
