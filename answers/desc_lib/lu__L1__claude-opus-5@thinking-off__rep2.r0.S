        .text
        .globl  lu
        .type   lu, @function

# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv

lu:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        # Save args
        mov     %rdi, %r14              # n
        mov     %rsi, %r15              # A
        mov     %rdx, %r13              # ipiv

        xor     %eax, %eax              # info = 0
        mov     %rax, -8(%rsp)          # not used; keep info in r12
        xor     %r12d, %r12d            # info = 0

        test    %r14, %r14
        jle     .Ldone

        lea     0(,%r14,8), %r11        # row stride in bytes = n*8
        mov     %r11, -16(%rsp)         # stash stride (red zone)

        xor     %rbx, %rbx              # k = 0

.Lkloop:
        cmp     %r14, %rbx
        jge     .Ldone

        mov     -16(%rsp), %r11         # stride

        # ---- pivot search: p = argmax_{i>=k} |A[i][k]|, smallest index ----
        mov     %rbx, %rcx              # i = k
        mov     %rbx, %rbp              # p = k
        # addr of A[k][k]
        mov     %rbx, %rax
        imul    %r11, %rax              # k*stride
        add     %r15, %rax
        lea     (%rax,%rbx,8), %r10     # r10 = &A[k][k]
        mov     %r10, %r9               # running pointer &A[i][k]
        movsd   (%r9), %xmm1
        andpd   .Labsmask(%rip), %xmm1  # best = |A[k][k]|
        inc     %rcx
        jmp     .Lpivtest
.Lpivloop:
        add     %r11, %r9
        movsd   (%r9), %xmm0
        andpd   .Labsmask(%rip), %xmm0
        comisd  %xmm1, %xmm0            # |A[i][k]| > best ?
        jbe     .Lpivnext
        movapd  %xmm0, %xmm1
        mov     %rcx, %rbp
.Lpivnext:
        inc     %rcx
.Lpivtest:
        cmp     %r14, %rcx
        jl      .Lpivloop

        mov     %rbp, (%r13,%rbx,8)     # ipiv[k] = p

        # A[p][k]
        mov     %rbp, %rax
        imul    %r11, %rax
        add     %r15, %rax
        mov     %rax, %r8               # r8 = &A[p][0]
        movsd   (%r8,%rbx,8), %xmm0
        xorpd   %xmm2, %xmm2
        ucomisd %xmm2, %xmm0
        jp      .Lnonzero               # NaN -> treat as nonzero
        je      .Lzeropivot

.Lnonzero:
        # ---- swap rows k and p (all n columns) if p != k ----
        cmp     %rbp, %rbx
        je      .Lnoswap
        mov     %rbx, %rax
        imul    %r11, %rax
        add     %r15, %rax
        mov     %rax, %r9               # &A[k][0]
        xor     %rcx, %rcx
.Lswaploop:
        movsd   (%r9,%rcx,8), %xmm0
        movsd   (%r8,%rcx,8), %xmm1
        movsd   %xmm1, (%r9,%rcx,8)
        movsd   %xmm0, (%r8,%rcx,8)
        inc     %rcx
        cmp     %r14, %rcx
        jl      .Lswaploop
.Lnoswap:

        # ---- scale column k below diagonal ----
        # r10 = &A[k][k]  (still valid)
        movsd   (%r10), %xmm1           # pivot
        # compute reciprocal? must match exact division semantics -> use divsd
        lea     (%r10,%r11), %r9        # &A[k+1][k]
        mov     %rbx, %rcx
        inc     %rcx
        cmp     %r14, %rcx
        jge     .Lupdate
.Lscaleloop:
        movsd   (%r9), %xmm0
        divsd   %xmm1, %xmm0
        movsd   %xmm0, (%r9)
        add     %r11, %r9
        inc     %rcx
        cmp     %r14, %rcx
        jl      .Lscaleloop
        jmp     .Lupdate

.Lzeropivot:
        test    %r12, %r12
        jnz     .Lupdate
        lea     1(%rbx), %r12           # info = k+1

.Lupdate:
        # ---- rank-1 update: A[i][j] -= A[i][k]*A[k][j], i,j in [k+1, n-1] ----
        mov     -16(%rsp), %r11
        lea     1(%rbx), %rcx           # i = k+1
        cmp     %r14, %rcx
        jge     .Lknext

        mov     %r14, %rdi
        sub     %rcx, %rdi              # cnt = n - (k+1) columns
        # &A[k][k+1]
        mov     %rbx, %rax
        imul    %r11, %rax
        add     %r15, %rax
        lea     (%rax,%rcx,8), %r10     # r10 = &A[k][k+1]
        # &A[k+1][0] base
        mov     %rcx, %rax
        imul    %r11, %rax
        add     %r15, %rax
        mov     %rax, %r8               # r8 = &A[i][0]

.Liloop:
        movsd   (%r8,%rbx,8), %xmm3     # A[i][k]
        vbroadcastsd %xmm3, %ymm3
        lea     (%r8,%rcx,8), %rsi      # &A[i][k+1]
        mov     %r10, %r9               # &A[k][k+1]
        mov     %rdi, %rax              # remaining count

        # 4-wide AVX loop
        cmp     $4, %rax
        jl      .Lvec1
.Lvec4:
        vmovupd (%r9), %ymm0
        vmulpd  %ymm3, %ymm0, %ymm0
        vmovupd (%rsi), %ymm1
        vsubpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi)
        add     $32, %r9
        add     $32, %rsi
        sub     $4, %rax
        cmp     $4, %rax
        jge     .Lvec4

.Lvec1:
        test    %rax, %rax
        jle     .Linext
.Lscal:
        vmovsd  (%r9), %xmm0
        vmulsd  %xmm3, %xmm0, %xmm0
        vmovsd  (%rsi), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi)
        add     $8, %r9
        add     $8, %rsi
        dec     %rax
        jnz     .Lscal

.Linext:
        add     %r11, %r8               # next row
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
