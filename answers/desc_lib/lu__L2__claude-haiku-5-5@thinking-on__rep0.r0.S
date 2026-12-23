# void-free LU factorization with partial pivoting (row-major, in place)
# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv
#
# Register map:
#   r12 = n            r13 = A base        r14 = ipiv base
#   r15 = return value rbx = k             rbp = pivot row p
#   r9  = n*8 (row stride in bytes)
#   rsi = row k base   rdi = &A[k][k]

    .text
    .globl lu
    .type lu, @function
lu:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12              # n
    mov %rsi, %r13              # A
    mov %rdx, %r14              # ipiv
    xor %r15, %r15              # ret = 0

    mov %r12, %r9
    shl $3, %r9                 # r9 = n*8

    pcmpeqd %xmm15, %xmm15
    psrlq $1, %xmm15            # xmm15 = 0x7fff...ffff (abs mask)

    xor %ebx, %ebx              # k = 0
.Lk:
    cmp %r12, %rbx
    jge .Ldone

    mov %rbx, %rax
    imul %r9, %rax
    lea (%r13,%rax), %rsi       # rsi = &A[k][0]
    lea (%rsi,%rbx,8), %rdi     # rdi = &A[k][k]

    # ---- pivot search: first index of maximal |A[i][k]|, i >= k ----
    mov %rbx, %rbp              # p = k
    movsd (%rdi), %xmm0
    andpd %xmm15, %xmm0         # best = |A[k][k]|
    mov %rdi, %rcx              # cursor = &A[i][k]
    mov %rbx, %rdx              # i = k
.Lsearch:
    add %r9, %rcx
    inc %rdx
    cmp %r12, %rdx
    jge .Lsearched
    movsd (%rcx), %xmm1
    andpd %xmm15, %xmm1
    ucomisd %xmm0, %xmm1
    jbe .Lsearch                # not strictly greater: keep earlier pivot
    movapd %xmm1, %xmm0
    mov %rdx, %rbp
    jmp .Lsearch
.Lsearched:
    # ---- zero check: pivot == 0 ? ----
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp .Lnonzero                # NaN: treat as nonzero
    jne .Lnonzero

    # zero pivot: p == k here, nothing to swap or eliminate
    test %r15, %r15
    jnz 1f
    lea 1(%rbx), %r15           # ret = k+1 for first zero pivot
1:  mov %rbp, (%r14,%rbx,8)
    inc %rbx
    jmp .Lk

.Lnonzero:
    mov %rbp, (%r14,%rbx,8)     # ipiv[k] = p
    cmp %rbx, %rbp
    je .Lnoswap

    # swap full rows k and p
    mov %rsi, %rax              # row k base
    mov %rbp, %rdx
    imul %r9, %rdx
    add %r13, %rdx              # row p base
    xor %ecx, %ecx
.Lswap:
    cmp %r12, %rcx
    jge .Lnoswap
    mov (%rax,%rcx,8), %r10
    mov (%rdx,%rcx,8), %r11
    mov %r11, (%rax,%rcx,8)
    mov %r10, (%rdx,%rcx,8)
    inc %rcx
    jmp .Lswap
.Lnoswap:
    movsd (%rdi), %xmm2         # pivot = A[k][k]

    mov %r12, %r10
    sub %rbx, %r10
    dec %r10                    # m = n-k-1
    jz .Lnext

    # ---- compute multipliers: A[i][k] /= pivot for i > k ----
    lea (%rdi,%r9), %rcx        # &A[k+1][k]
    mov %r10, %r11
.Ldiv:
    movsd (%rcx), %xmm1
    divsd %xmm2, %xmm1
    movsd %xmm1, (%rcx)
    add %r9, %rcx
    dec %r11
    jnz .Ldiv

    # ---- trailing update: A[i][j] -= A[i][k] * A[k][j], i,j > k ----
    lea (%rdi,%r9), %rcx        # &A[k+1][k]
    lea 8(%rdi), %rax           # &A[k][k+1]
    mov %r10, %r11              # rows remaining
.Lrow:
    movsd (%rcx), %xmm3         # l = A[i][k]
    unpcklpd %xmm3, %xmm3       # broadcast l
    lea 8(%rcx), %rdx           # &A[i][k+1]
    mov %rax, %r8               # &A[k][k+1]
    mov %r10, %rbp              # columns remaining
    cmp $2, %rbp
    jb .Ltail
.Lvec:
    movupd (%r8), %xmm4
    mulpd %xmm3, %xmm4
    movupd (%rdx), %xmm5
    subpd %xmm4, %xmm5
    movupd %xmm5, (%rdx)
    add $16, %r8
    add $16, %rdx
    sub $2, %rbp
    cmp $2, %rbp
    jae .Lvec
.Ltail:
    test %rbp, %rbp
    jz .Lrowend
    movsd (%r8), %xmm4
    mulsd %xmm3, %xmm4
    movsd (%rdx), %xmm5
    subsd %xmm4, %xmm5
    movsd %xmm5, (%rdx)
.Lrowend:
    add %r9, %rcx
    dec %r11
    jnz .Lrow

.Lnext:
    inc %rbx
    jmp .Lk

.Ldone:
    mov %r15, %rax

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size lu, .-lu

    .section .note.GNU-stack,"",@progbits
