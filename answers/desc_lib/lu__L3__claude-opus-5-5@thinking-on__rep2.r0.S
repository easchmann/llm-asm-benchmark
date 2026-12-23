# long lu(long n, double *A, long *ipiv)
# In-place LU factorisation with partial pivoting.
# A is n x n, row-major. Returns 0, or k+1 for the first column k whose
# pivot was zero.

    .section .rodata
    .align 8
.Labsmask:
    .quad 0x7fffffffffffffff

    .text
    .globl lu
    .type lu, @function
lu:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r8
    shlq    $3, %r8                 # r8 = row stride in bytes
    xorl    %eax, %eax              # info = 0
    xorl    %ecx, %ecx              # k = 0
    movq    %rsi, %r9               # r9 = &A[k][0]
    vmovsd  .Labsmask(%rip), %xmm15

.Lk:
    cmpq    %rdi, %rcx
    jge     .Ldone

    # Pivot search in column k, rows k..n-1
    leaq    (%r9,%rcx,8), %rbx      # rbx = &A[k][k]
    vmovsd  (%rbx), %xmm0
    vandpd  %xmm15, %xmm0, %xmm0    # max = |A[k][k]|
    movq    %rcx, %r10              # p = k
    leaq    1(%rcx), %r11           # i = k+1
    leaq    (%rbx,%r8), %r12        # &A[i][k]
.Lsearch:
    cmpq    %rdi, %r11
    jge     .Lsdone
    vmovsd  (%r12), %xmm1
    vandpd  %xmm15, %xmm1, %xmm1
    vucomisd %xmm0, %xmm1
    jbe     .Lsnext                 # not strictly greater (or unordered)
    vmovapd %xmm1, %xmm0
    movq    %r11, %r10
.Lsnext:
    incq    %r11
    addq    %r8, %r12
    jmp     .Lsearch
.Lsdone:
    movq    %r10, (%rdx,%rcx,8)     # ipiv[k] = p

    # Zero pivot?
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm0
    jp      .Lnz
    jne     .Lnz
    testq   %rax, %rax
    jnz     .Lnext
    leaq    1(%rcx), %rax
    jmp     .Lnext

.Lnz:
    # Swap rows k and p over full length
    cmpq    %rcx, %r10
    je      .Lnoswap
    movq    %r10, %r13
    imulq   %r8, %r13
    addq    %rsi, %r13              # r13 = &A[p][0]
    xorl    %r11d, %r11d
.Lswap:
    vmovsd  (%r9,%r11,8), %xmm1
    vmovsd  (%r13,%r11,8), %xmm2
    vmovsd  %xmm2, (%r9,%r11,8)
    vmovsd  %xmm1, (%r13,%r11,8)
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lswap
.Lnoswap:
    vmovsd  (%rbx), %xmm3           # pivot value
    movq    %rdi, %r14
    subq    %rcx, %r14
    decq    %r14                    # m = n-k-1
    leaq    8(%rbx), %r15           # src = &A[k][k+1]
    leaq    (%rbx,%r8), %r12        # &A[k+1][k]
    movq    %r14, %r11              # rows remaining
    movq    %r14, %r10
    andq    $-4, %r10               # vector limit

.Lrow:
    testq   %r11, %r11
    jz      .Lnext
    vmovsd  (%r12), %xmm4
    vdivsd  %xmm3, %xmm4, %xmm4     # l = A[i][k] / pivot
    vmovsd  %xmm4, (%r12)
    vbroadcastsd %xmm4, %ymm5
    leaq    8(%r12), %r13           # dst = &A[i][k+1]
    xorl    %ebp, %ebp              # j offset
.Lvec:
    cmpq    %r10, %rbp
    jge     .Ltail
    vmovupd (%r15,%rbp,8), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm6
    vmovupd (%r13,%rbp,8), %ymm7
    vsubpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r13,%rbp,8)
    addq    $4, %rbp
    jmp     .Lvec
.Ltail:
    cmpq    %r14, %rbp
    jge     .Lrowend
    vmovsd  (%r15,%rbp,8), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vmovsd  (%r13,%rbp,8), %xmm7
    vsubsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%r13,%rbp,8)
    incq    %rbp
    jmp     .Ltail
.Lrowend:
    addq    %r8, %r12
    decq    %r11
    jmp     .Lrow

.Lnext:
    incq    %rcx
    addq    %r8, %r9
    jmp     .Lk

.Ldone:
    vzeroupper
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size lu, .-lu

    .section .note.GNU-stack,"",@progbits
