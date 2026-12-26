    .text
    .globl  lu
    .type   lu, @function

# long lu(long n, double *A, long *ipiv)
#   rdi = n, rsi = A, rdx = ipiv
#
# Persistent registers:
#   r8  = n
#   rsi = A base
#   rdx = ipiv
#   r9  = k
#   rax = info
#   r10 = n*8 (row stride in bytes)

lu:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r8               # n
    xorl    %eax, %eax              # info = 0
    testq   %r8, %r8
    jle     .Ldone

    movq    %r8, %r10
    shlq    $3, %r10                # row stride in bytes

    xorq    %r9, %r9                # k = 0

#=====================================================================
.Lkloop:
    #---------------- pivot search ----------------
    # p = smallest i >= k maximizing |A[i][k]|
    movq    %r9, %r11
    imulq   %r10, %r11              # k * rowbytes
    leaq    (%rsi,%r11), %r12       # r12 = &A[k][0]
    leaq    (%r12,%r9,8), %r13      # r13 = &A[k][k]

    movq    %r9, %rbx               # p = k
    vmovsd  (%r13), %xmm0
    vandpd  .Labsmask(%rip), %xmm0, %xmm0   # best = |A[k][k]|

    leaq    1(%r9), %rcx            # i = k+1
    movq    %r13, %rbp              # ptr = &A[i][k], i=k
.Lpivloop:
    cmpq    %r8, %rcx
    jge     .Lpivdone
    addq    %r10, %rbp
    vmovsd  (%rbp), %xmm1
    vandpd  .Labsmask(%rip), %xmm1, %xmm1
    vcomisd %xmm0, %xmm1            # |A[i][k]| > best ?
    jbe     .Lpivnext
    vmovapd %xmm1, %xmm0
    movq    %rcx, %rbx
.Lpivnext:
    incq    %rcx
    jmp     .Lpivloop
.Lpivdone:
    movq    %rbx, (%rdx,%r9,8)      # ipiv[k] = p

    #---------------- A[p][k] == 0 ? ----------------
    movq    %rbx, %r11
    imulq   %r10, %r11
    leaq    (%rsi,%r11), %r14       # r14 = &A[p][0]
    vmovsd  (%r14,%r9,8), %xmm2     # A[p][k]
    vxorpd  %xmm3, %xmm3, %xmm3
    vucomisd %xmm3, %xmm2
    jp      .Lnonzero               # NaN counts as nonzero
    jne     .Lnonzero

    # zero pivot: record info if first
    testq   %rax, %rax
    jne     .Lafterpiv
    leaq    1(%r9), %rax            # info = k+1
    jmp     .Lafterpiv

.Lnonzero:
    #---------------- swap rows k and p ----------------
    cmpq    %r9, %rbx
    je      .Lnoswap
    xorq    %rcx, %rcx              # j = 0
    movq    %r8, %r11
    andq    $-4, %r11
.Lswap4:
    cmpq    %r11, %rcx
    jge     .Lswap1
    vmovupd (%r12,%rcx,8), %ymm4
    vmovupd (%r14,%rcx,8), %ymm5
    vmovupd %ymm5, (%r12,%rcx,8)
    vmovupd %ymm4, (%r14,%rcx,8)
    addq    $4, %rcx
    jmp     .Lswap4
.Lswap1:
    cmpq    %r8, %rcx
    jge     .Lnoswap
    vmovsd  (%r12,%rcx,8), %xmm4
    vmovsd  (%r14,%rcx,8), %xmm5
    vmovsd  %xmm5, (%r12,%rcx,8)
    vmovsd  %xmm4, (%r14,%rcx,8)
    incq    %rcx
    jmp     .Lswap1
.Lnoswap:

    #---------------- scale: A[i][k] /= A[k][k] ----------------
    vmovsd  (%r13), %xmm2           # pivot (post-swap A[k][k])
    leaq    1(%r9), %rcx            # i = k+1
    movq    %r13, %rbp
.Lscale:
    cmpq    %r8, %rcx
    jge     .Lafterpiv
    addq    %r10, %rbp              # &A[i][k]
    vmovsd  (%rbp), %xmm4
    vdivsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbp)
    incq    %rcx
    jmp     .Lscale

#---------------------------------------------------------------------
.Lafterpiv:
    # rank-1 update: A[i][j] -= A[i][k]*A[k][j], i,j in [k+1, n-1]
    leaq    1(%r9), %r15            # kk = k+1
    cmpq    %r8, %r15
    jge     .Lknext

    movq    %r8, %rbx
    subq    %r15, %rbx              # m = n - k - 1 (trailing width)
    leaq    (%r12,%r15,8), %r11     # &A[k][k+1]  (pivot row tail)

    movq    %r12, %rcx
    addq    %r10, %rcx              # rcx = &A[k+1][0]
    movq    %r15, %r14              # i = k+1

    movq    %rbx, %r12              # m16 = m & ~15   (r12 free now)
    andq    $-16, %r12
    movq    %rbx, %r13              # m4  = m & ~3
    andq    $-4, %r13

.Lirow:
    cmpq    %r8, %r14
    jge     .Lknext

    vbroadcastsd (%rcx,%r9,8), %ymm0    # l = A[i][k]
    leaq    (%rcx,%r15,8), %rbp         # &A[i][k+1]
    xorq    %rdi, %rdi                  # t = 0

.Lj16:
    cmpq    %r12, %rdi
    jge     .Lj4
    vmovupd (%r11,%rdi,8), %ymm1
    vmovupd 32(%r11,%rdi,8), %ymm2
    vmovupd 64(%r11,%rdi,8), %ymm4
    vmovupd 96(%r11,%rdi,8), %ymm5
    vmovupd (%rbp,%rdi,8), %ymm6
    vmovupd 32(%rbp,%rdi,8), %ymm7
    vmovupd 64(%rbp,%rdi,8), %ymm8
    vmovupd 96(%rbp,%rdi,8), %ymm9
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm4, %ymm4
    vmulpd  %ymm0, %ymm5, %ymm5
    vsubpd  %ymm1, %ymm6, %ymm6
    vsubpd  %ymm2, %ymm7, %ymm7
    vsubpd  %ymm4, %ymm8, %ymm8
    vsubpd  %ymm5, %ymm9, %ymm9
    vmovupd %ymm6, (%rbp,%rdi,8)
    vmovupd %ymm7, 32(%rbp,%rdi,8)
    vmovupd %ymm8, 64(%rbp,%rdi,8)
    vmovupd %ymm9, 96(%rbp,%rdi,8)
    addq    $16, %rdi
    jmp     .Lj16

.Lj4:
    cmpq    %r13, %rdi
    jge     .Lj1
    vmovupd (%r11,%rdi,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rbp,%rdi,8), %ymm6
    vsubpd  %ymm1, %ymm6, %ymm6
    vmovupd %ymm6, (%rbp,%rdi,8)
    addq    $4, %rdi
    jmp     .Lj4

.Lj1:
    cmpq    %rbx, %rdi
    jge     .Linext
    vmovsd  (%r11,%rdi,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rbp,%rdi,8), %xmm6
    vsubsd  %xmm1, %xmm6, %xmm6
    vmovsd  %xmm6, (%rbp,%rdi,8)
    incq    %rdi
    jmp     .Lj1

.Linext:
    addq    %r10, %rcx              # advance to next row
    incq    %r14
    jmp     .Lirow

.Lknext:
    incq    %r9
    cmpq    %r8, %r9
    jl      .Lkloop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   lu, .-lu

    .section .rodata
    .align  16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
