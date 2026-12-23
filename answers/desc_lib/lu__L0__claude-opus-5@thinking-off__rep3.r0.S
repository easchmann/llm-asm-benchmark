    .text
    .globl  lu
    .type   lu, @function

# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv
#
# outer-level register allocation:
#   rbx = n
#   r12 = A base
#   r13 = ipiv
#   r14 = stride in bytes (8*n)
#   r15 = k
#   rbp = &A[k*n + k]
#   rax = info
#   xmm15 = fabs mask (low 64 bits)

lu:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx              # n
    movq    %rsi, %r12              # A
    movq    %rdx, %r13              # ipiv
    movq    %rbx, %r14
    shlq    $3, %r14                # stride = 8n

    xorl    %eax, %eax              # info = 0
    xorl    %r15d, %r15d            # k = 0

    movq    $0x7fffffffffffffff, %rcx
    movq    %rcx, %xmm15            # abs mask

    movq    %r12, %rbp              # &A[0][0]

.Lk_loop:
    cmpq    %rbx, %r15
    jge     .Ldone

    #--------------------------------------------------
    # pivot search: p = argmax_{i>=k} |A[i][k]|, strict >
    #--------------------------------------------------
    vzeroupper
    movq    %r15, %rdi              # p = k
    movsd   (%rbp), %xmm0
    andpd   %xmm15, %xmm0           # best = |A[k][k]|
    leaq    1(%r15), %rsi           # i = k+1
    movq    %rbp, %rcx              # ptr = &A[k][k]
.Lpiv:
    cmpq    %rbx, %rsi
    jge     .Lpiv_end
    addq    %r14, %rcx              # ptr = &A[i][k]
    movsd   (%rcx), %xmm1
    andpd   %xmm15, %xmm1
    comisd  %xmm0, %xmm1            # |A[i][k]| > best ?
    jbe     .Lpiv_skip              # taken also when unordered (NaN)
    movapd  %xmm1, %xmm0
    movq    %rsi, %rdi              # p = i
.Lpiv_skip:
    incq    %rsi
    jmp     .Lpiv
.Lpiv_end:
    movq    %rdi, (%r13,%r15,8)     # ipiv[k] = p

    # r8 = &A[p][0]
    movq    %rdi, %rcx
    imulq   %r14, %rcx
    leaq    (%r12,%rcx), %r8

    # A[p][k] != 0.0 ?
    movsd   (%r8,%r15,8), %xmm1
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm1
    jp      .Lnz                    # NaN != 0.0 is true
    je      .Lzero                  # catches +0.0 and -0.0

.Lnz:
    #--------------------------------------------------
    # swap rows k and p (all n columns) if p != k
    #--------------------------------------------------
    cmpq    %r15, %rdi
    je      .Lnoswap
    movq    %rbp, %r9
    movq    %r15, %rcx
    shlq    $3, %rcx
    subq    %rcx, %r9               # r9 = &A[k][0]
    xorl    %ecx, %ecx              # j = 0
.Lswap:
    cmpq    %rbx, %rcx
    jge     .Lnoswap
    movsd   (%r9,%rcx,8), %xmm0
    movsd   (%r8,%rcx,8), %xmm1
    movsd   %xmm1, (%r9,%rcx,8)
    movsd   %xmm0, (%r8,%rcx,8)
    incq    %rcx
    jmp     .Lswap
.Lnoswap:

    #--------------------------------------------------
    # A[i][k] /= A[k][k], i = k+1 .. n-1
    #--------------------------------------------------
    movsd   (%rbp), %xmm0           # pivot
    leaq    1(%r15), %rsi
    movq    %rbp, %rcx
.Lscale:
    cmpq    %rbx, %rsi
    jge     .Lupd
    addq    %r14, %rcx
    movsd   (%rcx), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx)
    incq    %rsi
    jmp     .Lscale

.Lzero:
    testq   %rax, %rax
    jnz     .Lupd
    leaq    1(%r15), %rax           # info = k+1

    #--------------------------------------------------
    # trailing update:
    #   for i = k+1..n-1:
    #     l = A[i][k]
    #     for j = k+1..n-1: A[i][j] -= l * A[k][j]
    #--------------------------------------------------
.Lupd:
    movq    %rbx, %r10
    subq    %r15, %r10
    decq    %r10                    # m = n-1-k
    jle     .Lknext

    leaq    8(%rbp), %r11           # &A[k][k+1]
    movq    %rbp, %r9               # &A[i][k], advanced per row
    movq    %r10, %rsi              # i-loop trip count = m

.Lrow:
    addq    %r14, %r9               # &A[i][k]
    vbroadcastsd (%r9), %ymm2       # l = A[i][k]
    leaq    8(%r9), %rdi            # dst = &A[i][k+1]
    movq    %r11, %rcx              # src = &A[k][k+1]
    movq    %r10, %r8               # remaining j count

    cmpq    $4, %r8
    jb      .Ltail
.Lvec4:
    vmovupd (%rcx), %ymm0
    vmovupd (%rdi), %ymm1
    vmulpd  %ymm2, %ymm0, %ymm0
    vsubpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    addq    $32, %rcx
    addq    $32, %rdi
    subq    $4, %r8
    cmpq    $4, %r8
    jae     .Lvec4

.Ltail:
    testq   %r8, %r8
    jz      .Lrowend
.Ltail1:
    vmovsd  (%rcx), %xmm0
    vmovsd  (%rdi), %xmm1
    vmulsd  %xmm2, %xmm0, %xmm0
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq    $8, %rcx
    addq    $8, %rdi
    decq    %r8
    jnz     .Ltail1

.Lrowend:
    decq    %rsi
    jnz     .Lrow

.Lknext:
    incq    %r15
    addq    %r14, %rbp
    addq    $8, %rbp                # &A[k][k] -> &A[k+1][k+1]
    jmp     .Lk_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   lu, .-lu
    .section .note.GNU-stack,"",@progbits
