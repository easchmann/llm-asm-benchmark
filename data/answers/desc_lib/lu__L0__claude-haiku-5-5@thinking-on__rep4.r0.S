# LU factorization with partial pivoting (in place, row-major), matching the
# reference semantics exactly. Scalar SSE2 only, no FMA, no calls.
#
# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv
#
# Register use:
#   r12 = n            r13 = A            r14 = ipiv
#   r15 = n*8 (row stride in bytes)       rbp = info
#   rbx = k            rcx = k*8          r8  = p
#   r9  = i (loop)     rdx = j (loop)     rsi/rdi/r11 = element pointers
#   xmm7 = 0x7FFF...FFFF (abs mask)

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

        mov     %rdi, %r12              # n
        mov     %rsi, %r13              # A
        mov     %rdx, %r14              # ipiv
        mov     %r12, %r15
        shl     $3, %r15                # row stride in bytes
        xor     %ebp, %ebp              # info = 0

        pcmpeqd %xmm7, %xmm7
        psrlq   $1, %xmm7               # abs mask in each 64-bit lane

        xor     %ebx, %ebx              # k = 0
.Lk:
        cmp     %r12, %rbx
        jge     .Ldone

        mov     %rbx, %rcx
        shl     $3, %rcx                # rcx = k*8
        mov     %rbx, %rax
        imul    %r15, %rax              # rax = k*stride
        lea     (%r13,%rcx), %rdi       # rdi = &A[0,k]
        lea     (%rdi,%rax), %rsi       # rsi = &A[k,k]

        # pivot search: p = k, best = |A[k,k]|
        movsd   (%rsi), %xmm1
        andpd   %xmm7, %xmm1
        mov     %rbx, %r8               # p = k
        lea     1(%rbx), %r9            # i = k+1
        add     %r15, %rsi              # rsi = &A[i,k]
.Lpiv:
        cmp     %r12, %r9
        jge     .Lpivdone
        movsd   (%rsi), %xmm0
        andpd   %xmm7, %xmm0
        ucomisd %xmm1, %xmm0            # flags for xmm0 vs xmm1
        jbe     .Lpnext                 # not (|A[i,k]| > best)
        movapd  %xmm0, %xmm1
        mov     %r9, %r8                # p = i
.Lpnext:
        add     %r15, %rsi
        inc     %r9
        jmp     .Lpiv
.Lpivdone:
        mov     %r8, (%r14,%rbx,8)      # ipiv[k] = p

        # xmm1 = |A[p,k]|; test for != 0.0 (NaN counts as nonzero)
        xorpd   %xmm2, %xmm2
        ucomisd %xmm2, %xmm1
        jp      .Lnz
        jne     .Lnz

        # zero pivot
        test    %rbp, %rbp
        jnz     .Lupdate
        lea     1(%rbx), %rbp           # info = k+1
        jmp     .Lupdate

.Lnz:
        cmp     %r8, %rbx
        je      .Lnoswap

        # swap rows k and p (all n columns)
        mov     %r8, %rax
        imul    %r15, %rax
        lea     (%r13,%rax), %rsi       # rsi = row p
        mov     %rbx, %rax
        imul    %r15, %rax
        lea     (%r13,%rax), %rdi       # rdi = row k
        xor     %edx, %edx
.Lswap:
        movsd   (%rdi,%rdx,8), %xmm0
        movsd   (%rsi,%rdx,8), %xmm3
        movsd   %xmm3, (%rdi,%rdx,8)
        movsd   %xmm0, (%rsi,%rdx,8)
        inc     %rdx
        cmp     %r12, %rdx
        jl      .Lswap
.Lnoswap:
        # scale column k below diagonal: A[i,k] /= A[k,k]
        lea     (%r13,%rcx), %rdi       # &A[0,k]
        mov     %rbx, %rax
        imul    %r15, %rax              # k*stride
        movsd   (%rdi,%rax), %xmm4      # pivot A[k,k]
        lea     (%rdi,%rax), %rsi
        add     %r15, %rsi              # &A[k+1,k]
        lea     1(%rbx), %r9            # i = k+1
.Lscale:
        cmp     %r12, %r9
        jge     .Lupdate
        movsd   (%rsi), %xmm0
        divsd   %xmm4, %xmm0
        movsd   %xmm0, (%rsi)
        add     %r15, %rsi
        inc     %r9
        jmp     .Lscale

.Lupdate:
        # trailing update: A[i,j] -= A[i,k]*A[k,j], i,j > k
        mov     %rbx, %rax
        imul    %r15, %rax              # k*stride
        lea     (%r13,%rax), %rsi       # rsi = row k
        lea     (%rsi,%r15), %r11       # r11 = row k+1
        lea     1(%rbx), %r9            # i = k+1
.Lui:
        cmp     %r12, %r9
        jge     .Lnextk
        movsd   (%r11,%rcx), %xmm0      # A[i,k]
        lea     1(%rbx), %rdx           # j = k+1
.Luj:
        cmp     %r12, %rdx
        jge     .Lujdone
        movsd   (%rsi,%rdx,8), %xmm1    # A[k,j]
        mulsd   %xmm0, %xmm1            # A[i,k]*A[k,j]
        movsd   (%r11,%rdx,8), %xmm2    # A[i,j]
        subsd   %xmm1, %xmm2
        movsd   %xmm2, (%r11,%rdx,8)
        inc     %rdx
        jmp     .Luj
.Lujdone:
        add     %r15, %r11
        inc     %r9
        jmp     .Lui

.Lnextk:
        inc     %rbx
        jmp     .Lk

.Ldone:
        mov     %rbp, %rax              # return info

        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   lu, .-lu

        .section .note.GNU-stack,"",@progbits
