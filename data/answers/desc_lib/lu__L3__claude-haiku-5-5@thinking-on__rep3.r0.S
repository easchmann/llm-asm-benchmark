# x86-64 LU factorisation with partial pivoting (in place, row-major)
# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv
#   returns k+1 for the first zero pivot column k, else 0
#
# Register use:
#   r8  = n               r15 = row stride in bytes (n*8)
#   r12 = k               r13 = k*stride (byte offset of row k)
#   r10 = &A[k][0]        rdi = &A[k][k]
#   rbx = info (return)   rax = pivot row p
#   xmm7 = 0x7FFF... abs mask,  xmm0 = running max |a|,  xmm6 = pivot

        .text
        .globl  lu
        .type   lu, @function

lu:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r8               # n
        mov     %r8, %r15
        shl     $3, %r15                # stride = n*8
        xor     %ebx, %ebx              # info = 0
        xor     %r12d, %r12d            # k = 0

        pcmpeqd %xmm7, %xmm7
        psrlq   $1, %xmm7               # abs mask in each 64-bit lane

.Lcol:
        cmp     %r8, %r12
        jge     .Ldone

        mov     %r12, %r13
        imul    %r15, %r13              # r13 = k*stride
        lea     (%rsi,%r13), %r10       # r10 = &A[k][0]
        lea     (%r10,%r12,8), %rdi     # rdi = &A[k][k]

        # ---- pivot search over rows k..n-1 of column k ----
        movsd   (%rdi), %xmm0
        andpd   %xmm7, %xmm0            # best = |A[k][k]|
        mov     %r12, %rax              # p = k
        lea     1(%r12), %r9            # i = k+1
        mov     %rdi, %rcx              # rcx = &A[i][k] (i = k)
.Lsearch:
        cmp     %r8, %r9
        jge     .Lsdone
        add     %r15, %rcx
        movsd   (%rcx), %xmm1
        andpd   %xmm7, %xmm1
        ucomisd %xmm0, %xmm1            # compare |A[i][k]| with best
        jbe     .Lsnext                 # skip if <= (or unordered)
        movapd  %xmm1, %xmm0
        mov     %r9, %rax
.Lsnext:
        inc     %r9
        jmp     .Lsearch
.Lsdone:
        mov     %rax, (%rdx,%r12,8)     # ipiv[k] = p
        cmp     %r12, %rax
        je      .Lnoswap

        # ---- swap rows k and p over full length ----
        mov     %rax, %r11
        imul    %r15, %r11
        lea     (%rsi,%r11), %r14       # r14 = &A[p][0]
        xor     %r9d, %r9d
.Lswap:
        cmp     %r8, %r9
        jge     .Lnoswap
        movsd   (%r10,%r9,8), %xmm1
        movsd   (%r14,%r9,8), %xmm2
        movsd   %xmm2, (%r10,%r9,8)
        movsd   %xmm1, (%r14,%r9,8)
        inc     %r9
        jmp     .Lswap
.Lnoswap:

        # ---- zero pivot: record first occurrence, skip the column ----
        movsd   (%rdi), %xmm6           # pivot
        xorpd   %xmm5, %xmm5
        ucomisd %xmm5, %xmm6
        jne     .Lnz
        jp      .Lnz
        test    %rbx, %rbx
        jnz     .Lnext
        lea     1(%r12), %rbx
        jmp     .Lnext

.Lnz:
        # ---- scale: A[i][k] /= pivot for i > k ----
        lea     (%rdi,%r15), %rcx       # &A[k+1][k]
        lea     1(%r12), %r9
.Lscale:
        cmp     %r8, %r9
        jge     .Lscale_done
        movsd   (%rcx), %xmm1
        divsd   %xmm6, %xmm1
        movsd   %xmm1, (%rcx)
        add     %r15, %rcx
        inc     %r9
        jmp     .Lscale
.Lscale_done:

        # ---- eliminate: A[i][j] -= A[i][k] * A[k][j] for i,j > k ----
        lea     (%r10,%r15), %r14       # &A[k+1][0]
        lea     1(%r12), %r11           # i = k+1
.Lrow:
        cmp     %r8, %r11
        jge     .Lnext
        movsd   (%r14,%r12,8), %xmm1    # l = A[i][k]
        lea     1(%r12), %r9            # j = k+1
.Lupd:
        cmp     %r8, %r9
        jge     .Lupd_done
        movsd   (%r10,%r9,8), %xmm2     # A[k][j]
        mulsd   %xmm1, %xmm2            # l * A[k][j]
        movsd   (%r14,%r9,8), %xmm3     # A[i][j]
        subsd   %xmm2, %xmm3
        movsd   %xmm3, (%r14,%r9,8)
        inc     %r9
        jmp     .Lupd
.Lupd_done:
        add     %r15, %r14
        inc     %r11
        jmp     .Lrow

.Lnext:
        inc     %r12
        jmp     .Lcol

.Ldone:
        mov     %rbx, %rax
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   lu, .-lu

        .section .note.GNU-stack,"",@progbits
