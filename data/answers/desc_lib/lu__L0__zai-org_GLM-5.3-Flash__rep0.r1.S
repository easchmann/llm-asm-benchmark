# long lu(long n, double *A, long *ipiv)
# LU factorization with partial pivoting, row-major n x n matrix.
# System V AMD64: n -> rdi, A -> rsi, ipiv -> rdx, returns info in rax.

        .text
        .globl  lu
        .type   lu, @function
lu:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r12          # r12 = n
        mov     %rsi, %r13          # r13 = A
        mov     %rdx, %r14          # r14 = ipiv
        xor     %ebx, %ebx          # rbx = info = 0
        xor     %r15d, %r15d        # r15 = k = 0

        test    %r12, %r12
        jle     .Ldone              # safety: n <= 0 -> return 0

.Lkloop:
        # ---- pivot search: p = argmax_{i>=k} |A[i*n+k]| ----
        mov     %r15, %r10          # p = k
        lea     1(%r15), %rcx       # i = k+1
.Lpiv:
        cmp     %r12, %rcx
        jge     .Lpivd
        mov     %rcx, %rax
        imul    %r12, %rax
        add     %r15, %rax          # i*n + k
        movsd   (%r13, %rax, 8), %xmm0
        mov     %r10, %rax
        imul    %r12, %rax
        add     %r15, %rax          # p*n + k
        movsd   (%r13, %rax, 8), %xmm1
        andpd   .Labs(%rip), %xmm0  # |A[i][k]|
        andpd   .Labs(%rip), %xmm1  # |A[p][k]|
        ucomisd %xmm1, %xmm0
        jbe     .Lpnext             # not (|A[i][k]| > |A[p][k]|)
        mov     %rcx, %r10          # p = i
.Lpnext:
        inc     %rcx
        jmp     .Lpiv

.Lpivd:
        movq    %r10, (%r14, %r15, 8)   # ipiv[k] = p

        # ---- test A[p*n+k] != 0.0 ----
        mov     %r10, %rax
        imul    %r12, %rax
        add     %r15, %rax
        movsd   (%r13, %rax, 8), %xmm4   # xmm4 = pivot value
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm4             # compare pivot with 0.0
        jp      .Lnonzero                # NaN: C treats NaN != 0.0 as true
        je      .Liszero                 # == 0.0 (incl. -0.0)

.Lnonzero:
        # ---- swap rows k and p if p != k ----
        cmp     %r15, %r10
        je      .Lnoswap
        mov     %r15, %r8
        imul    %r12, %r8           # r8 = k*n
        mov     %r10, %r9
        imul    %r12, %r9           # r9 = p*n
        xor     %ecx, %ecx          # j = 0
.Lsw:
        cmp     %r12, %rcx
        jge     .Lnoswap
        movsd   (%r13, %r8, 8), %xmm0
        movsd   (%r13, %r9, 8), %xmm1
        movsd   %xmm1, (%r13, %r8, 8)
        movsd   %xmm0, (%r13, %r9, 8)
        inc     %r8
        inc     %r9
        inc     %rcx
        jmp     .Lsw

.Lnoswap:
        # ---- A[i*n+k] /= A[k*n+k] for i = k+1..n-1 ----
        lea     1(%r15), %rcx
.Lsc:
        cmp     %r12, %rcx
        jge     .Lupd
        mov     %rcx, %rax
        imul    %r12, %rax
        add     %r15, %rax          # i*n + k
        movsd   (%r13, %rax, 8), %xmm0
        divsd   %xmm4, %xmm0
        movsd   %xmm0, (%r13, %rax, 8)
        inc     %rcx
        jmp     .Lsc

.Liszero:
        test    %ebx, %ebx          # if (!info) info = k + 1
        jne     .Lupd
        lea     1(%r15), %rbx
        # fall through to update (it still runs on zero pivot)

.Lupd:
        # ---- A[i*n+j] -= A[i*n+k] * A[k*n+j], i,j = k+1..n-1 ----
        mov     %r15, %r8
        imul    %r12, %r8
        add     %r15, %r8           # r8 = k*n + k
        lea     1(%r15), %rcx       # i = k+1
.Lui:
        cmp     %r12, %rcx
        jge     .Lnxtk
        mov     %rcx, %rdi
        imul    %r12, %rdi
        add     %r15, %rdi          # rdi = i*n + k
        movsd   (%r13, %rdi, 8), %xmm5   # xmm5 = A[i*n+k]
        inc     %rdi                # rdi now = i*n + k + 1 = &A[i][k+1]
        lea     1(%r8), %r9         # r9 = k*n + k + 1 = &A[k][k+1]
        lea     1(%r15), %rsi       # j = k+1
.Luj:
        cmp     %r12, %rsi
        jge     .Lujd
        movsd   (%r13, %r9, 8), %xmm0    # A[k][j]
        mulsd   %xmm5, %xmm0             # * A[i][k]
        movsd   (%r13, %rdi, 8), %xmm1   # A[i][j]
        subsd   %xmm0, %xmm1             # A[i][j] -= product
        movsd   %xmm1, (%r13, %rdi, 8)
        inc     %r9
        inc     %rdi
        inc     %rsi
        jmp     .Luj
.Lujd:
        inc     %rcx
        jmp     .Lui

.Lnxtk:
        inc     %r15
        cmp     %r12, %r15
        jl      .Lkloop

.Ldone:
        mov     %rbx, %rax
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size   lu, .-lu

        .section .rodata
        .align 16
.Labs:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
