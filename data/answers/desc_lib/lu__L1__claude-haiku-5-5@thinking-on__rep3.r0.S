# lu(long n, double *A, long *ipiv) -> long info
# System V AMD64: rdi = n, rsi = A, rdx = ipiv
# Scalar SSE2 implementation. Multiply and subtract are separate
# (no FMA), so rounding matches the reference definition.

    .text
    .globl lu
    .type lu, @function

lu:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12              # n
    mov     %rsi, %rbx              # A
    mov     %rdx, %r13              # ipiv
    xor     %r14, %r14              # info = 0
    xor     %r15, %r15              # k = 0

    # xmm1 = 0x7fffffffffffffff in each lane (abs mask)
    pcmpeqd %xmm1, %xmm1
    psrlq   $1, %xmm1

.Lk_loop:
    cmp     %r12, %r15
    jge     .Ldone

    # ---- pivot search over rows i >= k in column k ----
    mov     %r15, %rax
    imul    %r12, %rax              # rax = k*n
    lea     (%rax,%r15), %rdx       # rdx = k*n + k
    movsd   (%rbx,%rdx,8), %xmm0
    andpd   %xmm1, %xmm0            # xmm0 = |A[k][k]| (current max)
    mov     %r15, %rcx              # p = k
    lea     1(%r15), %r8            # i = k+1
    lea     (%rdx,%r12), %r9        # index of A[i][k]

.Lsearch:
    cmp     %r12, %r8
    jge     .Lsearch_done
    movsd   (%rbx,%r9,8), %xmm2
    andpd   %xmm1, %xmm2            # |A[i][k]|
    ucomisd %xmm0, %xmm2            # flags for xmm2 vs xmm0
    jbe     .Lnext                  # not strictly greater -> skip
    movapd  %xmm2, %xmm0
    mov     %r8, %rcx               # p = i
.Lnext:
    add     %r12, %r9
    inc     %r8
    jmp     .Lsearch

.Lsearch_done:
    mov     %rcx, (%r13,%r15,8)     # ipiv[k] = p

    # ---- check A[p][k] != 0 ----
    mov     %rcx, %rax
    imul    %r12, %rax
    add     %r15, %rax              # rax = p*n + k
    movsd   (%rbx,%rax,8), %xmm2
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    jp      .Lnonzero               # unordered (NaN) -> nonzero
    jne     .Lnonzero

    # zero pivot: info = k+1 if info == 0; no swap, no scaling
    test    %r14, %r14
    jnz     .Lupdate
    lea     1(%r15), %r14
    jmp     .Lupdate

.Lnonzero:
    # ---- swap rows k and p (if p != k) ----
    cmp     %r15, %rcx
    je      .Lnoswap

    mov     %r15, %rdx
    imul    %r12, %rdx              # k*n
    lea     (%rbx,%rdx,8), %r10     # row k pointer
    mov     %rcx, %rsi
    imul    %r12, %rsi              # p*n
    lea     (%rbx,%rsi,8), %r11     # row p pointer

    xor     %r8, %r8
.Lswap_loop:
    cmp     %r12, %r8
    jge     .Lnoswap
    movsd   (%r10,%r8,8), %xmm4
    movsd   (%r11,%r8,8), %xmm5
    movsd   %xmm5, (%r10,%r8,8)
    movsd   %xmm4, (%r11,%r8,8)
    inc     %r8
    jmp     .Lswap_loop

.Lnoswap:
    # ---- scale column k below the diagonal: A[i][k] /= A[k][k] ----
    mov     %r15, %rax
    imul    %r12, %rax
    add     %r15, %rax              # rax = k*n + k
    movsd   (%rbx,%rax,8), %xmm6    # pivot
    lea     1(%r15), %r8            # i = k+1
    lea     (%rax,%r12), %r9        # index of A[k+1][k]

.Lscale:
    cmp     %r12, %r8
    jge     .Lupdate
    movsd   (%rbx,%r9,8), %xmm0
    divsd   %xmm6, %xmm0
    movsd   %xmm0, (%rbx,%r9,8)
    inc     %r8
    add     %r12, %r9
    jmp     .Lscale

    # ---- trailing update: A[i][j] -= A[i][k] * A[k][j], i,j > k ----
.Lupdate:
    mov     %r15, %rax
    imul    %r12, %rax
    lea     (%rbx,%rax,8), %r11     # row k pointer
    lea     1(%r15), %r8            # i = k+1

.Li_loop:
    cmp     %r12, %r8
    jge     .Lk_next
    mov     %r8, %rax
    imul    %r12, %rax
    lea     (%rbx,%rax,8), %r10     # row i pointer
    movsd   (%r10,%r15,8), %xmm0    # A[i][k]
    lea     1(%r15), %r9            # j = k+1

.Lj_loop:
    cmp     %r12, %r9
    jge     .Li_next
    movsd   (%r11,%r9,8), %xmm2     # A[k][j]
    mulsd   %xmm0, %xmm2            # A[i][k] * A[k][j]
    movsd   (%r10,%r9,8), %xmm3     # A[i][j]
    subsd   %xmm2, %xmm3
    movsd   %xmm3, (%r10,%r9,8)
    inc     %r9
    jmp     .Lj_loop

.Li_next:
    inc     %r8
    jmp     .Li_loop

.Lk_next:
    inc     %r15
    jmp     .Lk_loop

.Ldone:
    mov     %r14, %rax              # return info
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size lu, .-lu

    .section .note.GNU-stack,"",@progbits
