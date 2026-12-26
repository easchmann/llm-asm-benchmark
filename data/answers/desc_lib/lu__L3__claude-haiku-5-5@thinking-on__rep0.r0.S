# LU factorisation with partial pivoting, x86-64 System V, GNU as (AT&T)
#
# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A (row-major, n x n), rdx = ipiv
#
# Register use:
#   r12 = n            r13 = A            r14 = ipiv
#   r15 = info         r10 = n*8 (row stride in bytes)
#   rbx = k            rbp = p (pivot row)
#   r8  = &A[k][k]     r9, r11, rdi, rsi, rcx, rax = scratch
#   xmm0 = running max |a|, xmm3 = abs mask, xmm4 = pivot

    .text
    .globl lu
    .type  lu, @function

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
    xor     %r15d, %r15d            # info = 0

    test    %r12, %r12
    jle     .Ldone

    mov     %r12, %r10
    shl     $3, %r10                # row stride in bytes
    xor     %ebx, %ebx              # k = 0

.Lkloop:
    cmp     %r12, %rbx
    jge     .Lkdone

    # r8 = &A[k][k]
    mov     %rbx, %rax
    imul    %r10, %rax
    lea     (%r13,%rax), %r8
    lea     (%r8,%rbx,8), %r8

    # abs mask 0x7FFF...F in xmm3
    pcmpeqd %xmm3, %xmm3
    psrlq   $1, %xmm3

    # best = |A[k][k]|, p = k
    movsd   (%r8), %xmm0
    andpd   %xmm3, %xmm0
    mov     %rbx, %rbp
    lea     1(%rbx), %rcx           # i = k+1
    lea     (%r8,%r10), %r9         # &A[k+1][k]

.Lsearch:
    cmp     %r12, %rcx
    jge     .Lsearch_done
    movsd   (%r9), %xmm1
    andpd   %xmm3, %xmm1
    ucomisd %xmm0, %xmm1            # flags from xmm1 vs xmm0
    jbe     .Lsearch_next           # only strictly greater updates
    movapd  %xmm1, %xmm0
    mov     %rcx, %rbp
.Lsearch_next:
    add     %r10, %r9
    inc     %rcx
    jmp     .Lsearch

.Lsearch_done:
    mov     %rbp, (%r14,%rbx,8)     # ipiv[k] = p

    cmp     %rbx, %rbp
    je      .Lnoswap

    # swap rows k and p over full length
    mov     %rbx, %rax
    imul    %r10, %rax
    lea     (%r13,%rax), %r8
    mov     %rbp, %rax
    imul    %r10, %rax
    lea     (%r13,%rax), %r9
    xor     %ecx, %ecx
.Lswap:
    cmp     %r12, %rcx
    jge     .Lnoswap
    movsd   (%r8), %xmm1
    movsd   (%r9), %xmm2
    movsd   %xmm2, (%r8)
    movsd   %xmm1, (%r9)
    add     $8, %r8
    add     $8, %r9
    inc     %rcx
    jmp     .Lswap

.Lnoswap:
    # r8 = &A[k][k], xmm4 = pivot
    mov     %rbx, %rax
    imul    %r10, %rax
    lea     (%r13,%rax), %r8
    lea     (%r8,%rbx,8), %r8
    movsd   (%r8), %xmm4
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm4            # compare pivot with 0
    jp      .Lnonzero
    je      .Lzero

.Lnonzero:
    # divide entries below the diagonal in column k
    lea     (%r8,%r10), %r9         # &A[k+1][k]
    lea     1(%rbx), %rcx
.Ldiv:
    cmp     %r12, %rcx
    jge     .Ldiv_done
    movsd   (%r9), %xmm1
    divsd   %xmm4, %xmm1
    movsd   %xmm1, (%r9)
    add     %r10, %r9
    inc     %rcx
    jmp     .Ldiv
.Ldiv_done:

    # elimination: A[i][j] -= A[i][k] * A[k][j] for i,j > k
    lea     8(%r8), %r11            # &A[k][k+1]
    lea     (%r8,%r10), %r9         # &A[k+1][k]
    lea     1(%rbx), %rcx           # i = k+1
.Lelim_i:
    cmp     %r12, %rcx
    jge     .Lelim_done
    mov     %r12, %rax
    sub     %rbx, %rax
    dec     %rax                    # number of columns j > k
    jle     .Lelim_next
    movsd   (%r9), %xmm1            # l = A[i][k]
    lea     8(%r9), %rdi            # &A[i][k+1]
    mov     %r11, %rsi              # &A[k][k+1]
.Lelim_j:
    movsd   (%rsi), %xmm2
    mulsd   %xmm1, %xmm2            # l * A[k][j]
    movsd   (%rdi), %xmm5
    subsd   %xmm2, %xmm5
    movsd   %xmm5, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rax
    jnz     .Lelim_j
.Lelim_next:
    add     %r10, %r9
    inc     %rcx
    jmp     .Lelim_i
.Lelim_done:
    jmp     .Lnext_k

.Lzero:
    # zero pivot column: nothing to divide or eliminate
    test    %r15, %r15
    jnz     .Lnext_k
    lea     1(%rbx), %r15           # info = k+1 for first zero column

.Lnext_k:
    inc     %rbx
    jmp     .Lkloop

.Lkdone:
.Ldone:
    mov     %r15, %rax

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   lu, .-lu

    .section .note.GNU-stack,"",@progbits
