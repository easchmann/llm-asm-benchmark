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

        mov     %rdi, %r12          # r12 = n
        mov     %rsi, %r13          # r13 = A
        mov     %rdx, %r10          # r10 = ipiv (kept untouched elsewhere)
        xor     %ebx, %ebx          # rbx = info = 0
        xor     %r11, %r11          # r11 = k = 0

        test    %r12, %r12
        jle     .Lkend              # safety: n <= 0 -> return 0

.Lkloop:
        cmp     %r12, %r11          # k < n ?
        jge     .Lkend

        # ---- pivot search: p = argmax_{i>=k} |A[i*n+k]| ----
        mov     %r11, %rax          # p = k
        lea     1(%r11), %rcx       # i = k+1
.Lploop:
        cmp     %r12, %rcx
        jge     .Lpd
        mov     %rcx, %rsi
        imul    %r12, %rsi
        add     %r11, %rsi          # i*n + k
        movsd   (%r13, %rsi, 8), %xmm0
        mov     %rax, %rdi
        imul    %r12, %rdi
        add     %r11, %rdi          # p*n + k
        movsd   (%r13, %rdi, 8), %xmm1
        andpd   .Labsval(%rip), %xmm0   # |A[i][k]|
        andpd   .Labsval(%rip), %xmm1   # |A[p][k]|
        ucomisd %xmm1, %xmm0
        jbe     .Lpnext             # not (|A[i][k]| > |A[p][k]|)
        mov     %rcx, %rax          # p = i
.Lpnext:
        inc     %rcx
        jmp     .Lploop

.Lpd:
        movq    %rax, (%r10, %r11, 8)   # ipiv[k] = p

        # ---- test A[p*n+k] != 0.0 ----
        mov     %rax, %rdi
        imul    %r12, %rdi
        add     %r11, %rdi
        movsd   (%r13, %rdi, 8), %xmm0
        movapd  %xmm0, %xmm4        # xmm4 = pivot value (survives the swap)
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0        # compare with 0.0
        jp      .Lnonz              # NaN: C treats NaN != 0.0 as true
        je      .Lzero              # == 0.0 (incl. -0.0)
.Lnonz:
        # ---- swap rows k and p if p != k ----
        mov     %rax, %r8           # p
        cmp     %r11, %r8
        je      .Lnoswap
        mov     %r12, %rsi
        imul    %r11, %rsi          # rsi = k*n
        mov     %r12, %rdi
        imul    %rax, %rdi          # rdi = p*n
        xor     %ecx, %ecx          # j = 0
.Lswap:
        cmp     %r12, %rcx          # j < n ?
        jge     .Lnoswap
        movsd   (%r13, %rsi, 8), %xmm2
        movsd   (%r13, %rdi, 8), %xmm3
        movsd   %xmm3, (%r13, %rsi, 8)
        movsd   %xmm2, (%r13, %rdi, 8)
        inc     %rsi
        inc     %rdi
        inc     %rcx
        jmp     .Lswap
.Lnoswap:
        # ---- A[i*n+k] /= A[k*n+k] for i = k+1..n-1 ----
        lea     1(%r11), %rcx
.Ldiv:
        cmp     %r12, %rcx
        jge     .Lupd
        mov     %rcx, %rdi
        imul    %r12, %rdi
        add     %r11, %rdi          # i*n + k
        movsd   (%r13, %rdi, 8), %xmm0
        divsd   %xmm4, %xmm0        # A[i][k] / pivot
        movsd   %xmm0, (%r13, %rdi, 8)
        inc     %rcx
        jmp     .Ldiv

.Lzero:
        test    %ebx, %ebx          # if (!info) info = k + 1
        jne     .Lupd
        lea     1(%r11), %rbx
        # fall through

.Lupd:
        # ---- A[i*n+j] -= A[i*n+k] * A[k*n+j], i,j = k+1..n-1 ----
        mov     %r12, %r8
        imul    %r11, %r8
        add     %r11, %r8           # r8 = k*n + k
        lea     1(%r11), %rcx       # i = k+1
.Lui:
        cmp     %r12, %rcx
        jge     .Luid
        mov     %rcx, %rdi
        imul    %r12, %rdi
        add     %r11, %rdi          # rdi = i*n + k  (running: A[i][j])
        movsd   (%r13, %rdi, 8), %xmm5   # A[i*n+k]
        lea     1(%r8), %r9         # r9 = k*n + k + 1 (running: A[k][j])
        lea     1(%r11), %rsi       # j = k+1
.Luj:
        cmp     %r12, %rsi          # j < n ?
        jge     .Lujd
        movsd   (%r13, %r9, 8), %xmm0    # A[k][j]
        mulsd   %xmm5, %xmm0             # * A[i][k]
        movsd   (%r13, %rdi, 8), %xmm1   # A[i][j]
        subsd   %xmm0, %xmm1             # -= product
        movsd   %xmm1, (%r13, %rdi, 8)
        inc     %r9
        inc     %rdi
        inc     %rsi
        jmp     .Luj
.Lujd:
        inc     %rcx
        jmp     .Lui
.Luid:
        inc     %r11
        jmp     .Lkloop

.Lkend:
        mov     %ebx, %eax
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size   lu, .-lu

        .section .rodata
        .align 16
.Labsval:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
