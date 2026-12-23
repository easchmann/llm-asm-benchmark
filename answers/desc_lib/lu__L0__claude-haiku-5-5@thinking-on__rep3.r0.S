# long lu(long n, double *A, long *ipiv)
# LU factorization with partial pivoting, row-major A, System V AMD64 ABI.
# rdi = n, rsi = A, rdx = ipiv. Returns info in rax.
# Uses only SSE2 scalar instructions and no calls.

        .section .rodata
        .align 16
absmask:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff

        .text
        .globl lu
        .type lu, @function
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
        xor     %r15, %r15              # r15 = info = 0
        mov     %r12, %r10
        shl     $3, %r10                # r10 = row stride in bytes (n*8)
        xor     %ebx, %ebx              # rbx = k = 0

.Lk_loop:
        cmp     %r12, %rbx
        jge     .Ldone

        # rcx = &A[k][k]
        mov     %rbx, %rax
        imul    %r10, %rax
        lea     (%r13,%rax), %rax
        lea     (%rax,%rbx,8), %rcx

        # p = k; xmm1 = |A[k][k]|
        mov     %rbx, %rbp
        movsd   (%rcx), %xmm1
        andpd   absmask(%rip), %xmm1

        # scan i = k+1 .. n-1 in column k
        lea     1(%rbx), %r8            # i = k+1
        mov     %rcx, %rdx
        add     %r10, %rdx              # rdx = &A[i][k]
.Lpiv:
        cmp     %r12, %r8
        jge     .Lpiv_done
        movsd   (%rdx), %xmm0
        andpd   absmask(%rip), %xmm0
        ucomisd %xmm1, %xmm0            # ja  <=> |A[i][k]| > |A[p][k]| (NaN-safe)
        jbe     .Lpiv_next
        movapd  %xmm0, %xmm1
        mov     %r8, %rbp               # p = i
.Lpiv_next:
        add     %r10, %rdx
        inc     %r8
        jmp     .Lpiv
.Lpiv_done:

        # ipiv[k] = p
        mov     %rbp, (%r14,%rbx,8)

        # xmm0 = A[p][k]
        mov     %rbp, %rax
        imul    %r10, %rax
        lea     (%r13,%rax), %rax
        lea     (%rax,%rbx,8), %rax
        movsd   (%rax), %xmm0

        xorpd   %xmm2, %xmm2
        ucomisd %xmm2, %xmm0            # ZF=1,PF=0 only when value == 0
        jp      .Lnz
        jne     .Lnz

        # zero pivot: else if (!info) info = k+1
        test    %r15, %r15
        jnz     .Lupdate
        lea     1(%rbx), %r15
        jmp     .Lupdate

.Lnz:
        # swap rows k and p if p != k
        cmp     %rbx, %rbp
        je      .Lnoswap

        mov     %rbx, %rax
        imul    %r10, %rax
        lea     (%r13,%rax), %rdi       # rdi = row k base
        mov     %rbp, %rax
        imul    %r10, %rax
        lea     (%r13,%rax), %rdx       # rdx = row p base
        xor     %ecx, %ecx              # j = 0
.Lswap:
        cmp     %r12, %rcx
        jge     .Lnoswap
        movsd   (%rdi,%rcx,8), %xmm0
        movsd   (%rdx,%rcx,8), %xmm1
        movsd   %xmm1, (%rdi,%rcx,8)
        movsd   %xmm0, (%rdx,%rcx,8)
        inc     %rcx
        jmp     .Lswap
.Lnoswap:

        # scale column k below the diagonal: A[i][k] /= A[k][k]
        mov     %rbx, %rax
        imul    %r10, %rax
        lea     (%r13,%rax), %rdi       # rdi = row k base
        movsd   (%rdi,%rbx,8), %xmm3    # pivot = A[k][k]
        lea     1(%rbx), %r8            # i = k+1
        lea     (%rdi,%r10), %rdx       # rdx = row k+1 base
.Lscale:
        cmp     %r12, %r8
        jge     .Lscale_done
        movsd   (%rdx,%rbx,8), %xmm0
        divsd   %xmm3, %xmm0
        movsd   %xmm0, (%rdx,%rbx,8)
        add     %r10, %rdx
        inc     %r8
        jmp     .Lscale
.Lscale_done:

.Lupdate:
        # trailing update: A[i][j] -= A[i][k] * A[k][j], i,j > k
        mov     %rbx, %rax
        imul    %r10, %rax
        lea     (%r13,%rax), %rdi       # rdi = row k base
        lea     1(%rbx), %r8            # i = k+1
        lea     (%rdi,%r10), %rsi       # rsi = row i base
.Lui:
        cmp     %r12, %r8
        jge     .Lu_done
        movsd   (%rsi,%rbx,8), %xmm2    # aik = A[i][k]
        lea     1(%rbx), %r9            # j = k+1
.Luj:
        cmp     %r12, %r9
        jge     .Luj_done
        movsd   (%rdi,%r9,8), %xmm0     # A[k][j]
        mulsd   %xmm2, %xmm0            # aik * A[k][j]
        movsd   (%rsi,%r9,8), %xmm1     # A[i][j]
        subsd   %xmm0, %xmm1
        movsd   %xmm1, (%rsi,%r9,8)
        inc     %r9
        jmp     .Luj
.Luj_done:
        add     %r10, %rsi
        inc     %r8
        jmp     .Lui
.Lu_done:

        inc     %rbx
        jmp     .Lk_loop

.Ldone:
        mov     %r15, %rax              # return info

        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   lu, .-lu

        .section .note.GNU-stack,"",@progbits
