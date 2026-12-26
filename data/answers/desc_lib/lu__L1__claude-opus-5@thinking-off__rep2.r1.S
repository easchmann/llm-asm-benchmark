        .text
        .globl  lu
        .type   lu, @function

# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv
#
# Register plan (after prologue):
#   r14 = n
#   r15 = A base
#   r13 = ipiv
#   r12 = info
#   rbx = k
#   rbp = row stride in bytes (n*8)
# Everything else is scratch.

lu:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r14              # n
        mov     %rsi, %r15              # A
        mov     %rdx, %r13              # ipiv
        xor     %r12d, %r12d            # info = 0

        test    %r14, %r14
        jle     .Ldone

        mov     %r14, %rbp
        shl     $3, %rbp                # stride = n*8 bytes

        xor     %ebx, %ebx              # k = 0

.Lkloop:
        cmp     %r14, %rbx
        jge     .Ldone

        # ---------------------------------------------------------------
        # pivot search: p = smallest i >= k maximizing |A[i][k]|
        # ---------------------------------------------------------------
        mov     %rbx, %rax
        imul    %rbp, %rax
        add     %r15, %rax
        lea     (%rax,%rbx,8), %r10     # r10 = &A[k][k]

        mov     %r10, %r9               # walking &A[i][k]
        mov     %rbx, %r11              # p = k
        mov     %rbx, %rcx              # i = k
        movsd   (%r9), %xmm1
        andpd   .Labsmask(%rip), %xmm1  # best = |A[k][k]|
        inc     %rcx
        jmp     .Lpivtest

.Lpivloop:
        add     %rbp, %r9
        movsd   (%r9), %xmm0
        andpd   .Labsmask(%rip), %xmm0
        comisd  %xmm1, %xmm0            # |A[i][k]| > best ?
        jbe     .Lpivnext
        movapd  %xmm0, %xmm1
        mov     %rcx, %r11              # p = i
.Lpivnext:
        inc     %rcx
.Lpivtest:
        cmp     %r14, %rcx
        jl      .Lpivloop

        mov     %r11, (%r13,%rbx,8)     # ipiv[k] = p

        # &A[p][0] -> r8
        mov     %r11, %rax
        imul    %rbp, %rax
        add     %r15, %rax
        mov     %rax, %r8

        # test A[p][k] != 0
        movsd   (%r8,%rbx,8), %xmm0
        xorpd   %xmm2, %xmm2
        ucomisd %xmm2, %xmm0
        jp      .Lnonzero               # NaN counts as nonzero
        je      .Lzeropivot

.Lnonzero:
        # ---------------------------------------------------------------
        # swap rows k and p (all n columns) when p != k
        # ---------------------------------------------------------------
        cmp     %r11, %rbx
        je      .Lnoswap

        mov     %rbx, %rax
        imul    %rbp, %rax
        add     %r15, %rax
        mov     %rax, %r9               # &A[k][0]
        xor     %ecx, %ecx
.Lswaploop:
        movsd   (%r9,%rcx,8), %xmm0
        movsd   (%r8,%rcx,8), %xmm1
        movsd   %xmm1, (%r9,%rcx,8)
        movsd   %xmm0, (%r8,%rcx,8)
        inc     %rcx
        cmp     %r14, %rcx
        jl      .Lswaploop
.Lnoswap:

        # ---------------------------------------------------------------
        # scale column k below the diagonal:  A[i][k] /= A[k][k]
        # (r10 = &A[k][k], address unchanged by the swap)
        # ---------------------------------------------------------------
        movsd   (%r10), %xmm1           # pivot value (post-swap)
        lea     1(%rbx), %rcx           # i = k+1
        cmp     %r14, %rcx
        jge     .Lupdate
        mov     %r10, %r9
        add     %rbp, %r9               # &A[k+1][k]
.Lscaleloop:
        movsd   (%r9), %xmm0
        divsd   %xmm1, %xmm0
        movsd   %xmm0, (%r9)
        add     %rbp, %r9
        inc     %rcx
        cmp     %r14, %rcx
        jl      .Lscaleloop
        jmp     .Lupdate

.Lzeropivot:
        test    %r12, %r12
        jnz     .Lupdate
        lea     1(%rbx), %r12           # info = k+1

.Lupdate:
        # ---------------------------------------------------------------
        # trailing update: A[i][j] -= A[i][k]*A[k][j]
        #   i, j in [k+1, n-1]
        # ---------------------------------------------------------------
        lea     1(%rbx), %rcx           # i = k+1
        cmp     %r14, %rcx
        jge     .Lknext

        mov     %r14, %rdx
        sub     %rcx, %rdx              # cnt = n-k-1  (columns per row)

        # &A[k][k+1]
        mov     %rbx, %rax
        imul    %rbp, %rax
        add     %r15, %rax
        lea     (%rax,%rcx,8), %r10     # r10 = &A[k][k+1]

        # &A[k+1][k]  -> walking row pointer at column k
        mov     %rcx, %rax
        imul    %rbp, %rax
        add     %r15, %rax
        lea     (%rax,%rbx,8), %r8      # r8 = &A[i][k]

.Liloop:
        vbroadcastsd (%r8), %ymm3       # A[i][k] in all lanes
        lea     8(%r8), %rdi            # &A[i][k+1]
        mov     %r10, %r9               # &A[k][k+1]
        mov     %rdx, %rax              # remaining columns

        cmp     $4, %rax
        jl      .Ltail
.Lvec4:
        vmovupd (%r9), %ymm0
        vmulpd  %ymm3, %ymm0, %ymm0
        vmovupd (%rdi), %ymm1
        vsubpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rdi)
        add     $32, %r9
        add     $32, %rdi
        sub     $4, %rax
        cmp     $4, %rax
        jge     .Lvec4

.Ltail:
        test    %rax, %rax
        jle     .Linext
.Lscal:
        vmovsd  (%r9), %xmm0
        vmulsd  %xmm3, %xmm0, %xmm0
        vmovsd  (%rdi), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi)
        add     $8, %r9
        add     $8, %rdi
        dec     %rax
        jnz     .Lscal

.Linext:
        add     %rbp, %r8               # next row (same column k)
        inc     %rcx
        cmp     %r14, %rcx
        jl      .Liloop

.Lknext:
        inc     %rbx
        jmp     .Lkloop

.Ldone:
        vzeroupper
        mov     %r12, %rax
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   lu, .-lu

        .section .rodata.cst16,"aM",@progbits,16
        .align  16
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
