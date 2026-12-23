    .text
    .globl lu
    .type   lu, @function

# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv
#
# Register plan (main loop):
#   rdi = n
#   rsi = A base
#   rdx = ipiv
#   rbx = k (current column)
#   r12 = n*8 (row stride in bytes)
#   r13 = info
#   r14 = &A[k*n + k]  (pointer to pivot element)
#
lu:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    xorl    %r13d, %r13d            # info = 0
    xorl    %ebx, %ebx              # k = 0
    movq    %rdi, %r12
    shlq    $3, %r12                # r12 = n*8 = row stride in bytes
    movq    %rsi, %r14              # r14 = &A[0][0] = &A[k*n+k] for k=0

.Lk_loop:
    cmpq    %rdi, %rbx
    jge     .Ldone

# ---------------------------------------------------------------
# Find pivot: smallest i >= k maximizing |A[i][k]|
#   r8  = best index p
#   xmm0 = best |value|
#   r9  = candidate index i
#   r10 = &A[i][k]
# ---------------------------------------------------------------
    movq    %rbx, %r8               # p = k
    movq    %r14, %r10              # &A[k][k]
    movsd   (%r10), %xmm0
    andpd   .Labsmask(%rip), %xmm0  # best = |A[k][k]|
    leaq    1(%rbx), %r9            # i = k+1
    jmp     .Lpiv_cond
.Lpiv_loop:
    addq    %r12, %r10              # advance one row
    movsd   (%r10), %xmm1
    andpd   .Labsmask(%rip), %xmm1
    comisd  %xmm0, %xmm1            # strictly greater keeps smallest index
    jbe     .Lpiv_next
    movapd  %xmm1, %xmm0
    movq    %r9, %r8
.Lpiv_next:
    incq    %r9
.Lpiv_cond:
    cmpq    %rdi, %r9
    jl      .Lpiv_loop

    movq    %r8, (%rdx,%rbx,8)      # ipiv[k] = p

# ---------------------------------------------------------------
# Check A[p][k] != 0
# ---------------------------------------------------------------
    movq    %r8, %rax
    imulq   %r12, %rax              # p * n * 8
    addq    %rsi, %rax              # &A[p][0]
    movq    %rax, %r15              # r15 = &A[p][0]
    movsd   (%r15,%rbx,8), %xmm2    # A[p][k]
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    jp      .Lnonzero               # NaN -> treat as nonzero
    jne     .Lnonzero

    # A[p][k] == 0
    testq   %r13, %r13
    jnz     .Lupdate                # info already set
    leaq    1(%rbx), %r13           # info = k+1
    jmp     .Lupdate

.Lnonzero:
# ---------------------------------------------------------------
# Swap rows k and p (all n columns) if p != k
# ---------------------------------------------------------------
    cmpq    %rbx, %r8
    je      .Lno_swap

    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %rsi, %rax              # &A[k][0]
    movq    %rax, %r9               # r9 = row k pointer
    movq    %r15, %r10              # r10 = row p pointer
    xorl    %ecx, %ecx              # j = 0

    movq    %rdi, %r11
    andq    $-4, %r11               # n rounded down to multiple of 4
    jmp     .Lswp4_cond
.Lswp4:
    vmovupd (%r9,%rcx,8), %ymm0
    vmovupd (%r10,%rcx,8), %ymm1
    vmovupd %ymm1, (%r9,%rcx,8)
    vmovupd %ymm0, (%r10,%rcx,8)
    addq    $4, %rcx
.Lswp4_cond:
    cmpq    %r11, %rcx
    jl      .Lswp4

    jmp     .Lswp1_cond
.Lswp1:
    movsd   (%r9,%rcx,8), %xmm0
    movsd   (%r10,%rcx,8), %xmm1
    movsd   %xmm1, (%r9,%rcx,8)
    movsd   %xmm0, (%r10,%rcx,8)
    incq    %rcx
.Lswp1_cond:
    cmpq    %rdi, %rcx
    jl      .Lswp1

.Lno_swap:
# ---------------------------------------------------------------
# Scale column below diagonal: A[i][k] /= A[k][k]
# ---------------------------------------------------------------
    movsd   (%r14), %xmm7           # pivot = A[k][k] (after swap)
    leaq    1(%rbx), %r9            # i = k+1
    cmpq    %rdi, %r9
    jge     .Lupdate

    movq    %r14, %r10              # &A[k][k]
    # Build reciprocal only when safe (|pivot| not subnormal-ish) --
    # for exact behavior match, use true division.
.Lscale_loop:
    addq    %r12, %r10              # &A[i][k]
    movsd   (%r10), %xmm1
    divsd   %xmm7, %xmm1
    movsd   %xmm1, (%r10)
    incq    %r9
    cmpq    %rdi, %r9
    jl      .Lscale_loop

# ---------------------------------------------------------------
# Rank-1 update: for i in k+1..n-1, j in k+1..n-1
#   A[i][j] -= A[i][k] * A[k][j]
#
#   r8  = &A[k][k+1]   (pivot row, start of j range)
#   r9  = i
#   r10 = &A[i][k]
#   r11 = count of j entries = n-1-k
# ---------------------------------------------------------------
.Lupdate:
    movq    %rdi, %r11
    subq    %rbx, %r11
    decq    %r11                    # m = n-1-k
    jle     .Lk_next

    leaq    8(%r14), %r8            # &A[k][k+1]
    movq    %r14, %r10              # &A[k][k]
    movq    %r11, %r15
    andq    $-4, %r15               # m rounded down to multiple of 4
    leaq    1(%rbx), %r9            # i = k+1

.Lrow_loop:
    addq    %r12, %r10              # &A[i][k]
    vbroadcastsd (%r10), %ymm2      # ymm2 = A[i][k] (x4)
    leaq    8(%r10), %rax           # &A[i][k+1]
    xorl    %ecx, %ecx              # j offset = 0
    jmp     .Lcol4_cond

.Lcol4:
    vmovupd (%rax,%rcx,8), %ymm0    # A[i][k+1+j..]
    vmovupd (%r8,%rcx,8), %ymm1     # A[k][k+1+j..]
    vmulpd  %ymm2, %ymm1, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%rcx,8)
    addq    $4, %rcx
.Lcol4_cond:
    cmpq    %r15, %rcx
    jl      .Lcol4

    jmp     .Lcol1_cond
.Lcol1:
    vmovsd  (%rax,%rcx,8), %xmm0
    vmovsd  (%r8,%rcx,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax,%rcx,8)
    incq    %rcx
.Lcol1_cond:
    cmpq    %r11, %rcx
    jl      .Lcol1

    incq    %r9
    cmpq    %rdi, %r9
    jl      .Lrow_loop

.Lk_next:
    incq    %rbx
    addq    %r12, %r14
    addq    $8, %r14                # &A[k+1][k+1]
    jmp     .Lk_loop

.Ldone:
    vzeroupper
    movq    %r13, %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   lu, .-lu

    .section .rodata
    .align  16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
