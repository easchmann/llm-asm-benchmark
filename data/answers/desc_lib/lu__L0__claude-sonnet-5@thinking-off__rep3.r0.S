# long lu(long n, double *A, long *ipiv)
# SysV x86-64, AT&T syntax, GAS.
# n -> rdi, A -> rsi, ipiv -> rdx
#
# Register usage within the function body (callee-saved regs hold persistent state):
#   r12 = n
#   r13 = A
#   r14 = ipiv
#   r15 = info            (must never be clobbered except deliberately)
#   rbx = k                (outer loop variable)
#   rbp, r8..r11, rax, rcx, rdx = scratch

    .text
    .globl lu
    .type lu, @function

lu:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    movq    %rdi, %r12        # n
    movq    %rsi, %r13        # A
    movq    %rdx, %r14        # ipiv

    xorq    %r15, %r15        # info = 0

    testq   %r12, %r12
    jle     .Ldone

    xorq    %rbx, %rbx        # k = 0

.Lkloop:
    cmpq    %r12, %rbx
    jge     .Ldone

    movq    %rbx, %rbp        # p = k

    # pointer to A[k*n+k]
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    leaq    (%r13,%rax,8), %r9

    movsd   (%r9), %xmm0
    andpd   .Labsmask(%rip), %xmm0

    movq    %r12, %r8
    shlq    $3, %r8             # stride bytes = n*8

    leaq    1(%rbx), %rcx       # i = k+1
    leaq    (%r9,%r8), %r11     # &A[i*n+k], i=k+1

.Lpivscan:
    cmpq    %r12, %rcx
    jge     .Lpivdone
    movsd   (%r11), %xmm1
    andpd   .Labsmask(%rip), %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .Lpivscan_next
    movapd  %xmm1, %xmm0
    movq    %rcx, %rbp
.Lpivscan_next:
    addq    %r8, %r11
    incq    %rcx
    jmp     .Lpivscan

.Lpivdone:
    movq    %rbp, (%r14,%rbx,8)

    movq    %rbp, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    leaq    (%r13,%rax,8), %r9
    movsd   (%r9), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .Lsingular

    cmpq    %rbx, %rbp
    je      .Lnoswap

    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r10

    movq    %rbp, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r11

    xorq    %rcx, %rcx
.Lswaploop:
    cmpq    %r12, %rcx
    jge     .Lnoswap
    movsd   (%r10,%rcx,8), %xmm2
    movsd   (%r11,%rcx,8), %xmm3
    movsd   %xmm3, (%r10,%rcx,8)
    movsd   %xmm2, (%r11,%rcx,8)
    incq    %rcx
    jmp     .Lswaploop

.Lnoswap:
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %rbx, %rax
    leaq    (%r13,%rax,8), %r9
    movsd   (%r9), %xmm0

    movq    %r12, %r8
    shlq    $3, %r8

    leaq    (%r9,%r8), %r11
    leaq    1(%rbx), %rcx
.Ldivloop:
    cmpq    %r12, %rcx
    jge     .Lafterdiv
    movsd   (%r11), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%r11)
    addq    %r8, %r11
    incq    %rcx
    jmp     .Ldivloop

.Lsingular:
    testq   %r15, %r15
    jnz     .Lafterdiv
    leaq    1(%rbx), %r15

.Lafterdiv:
    # Rank-1 update for i=k+1..n-1, j=k+1..n-1:
    #   A[i*n+j] -= A[i*n+k] * A[k*n+j]
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r10     # row k base ptr

    movq    %r12, %r8
    shlq    $3, %r8                  # stride bytes

    leaq    (%r10,%r8), %r9          # row i base ptr, i=k+1
    leaq    1(%rbx), %rcx            # i = k+1  (outer loop var)

.Liloop:
    cmpq    %r12, %rcx
    jge     .Lkdone

    movsd   (%r9,%rbx,8), %xmm0      # factor = A[i*n+k]

    leaq    1(%rbx), %rdx
    movq    %r12, %rax
    subq    %rdx, %rax               # count = n - (k+1)
    testq   %rax, %rax
    jle     .Lilnext

    leaq    (%r9,%rdx,8), %r11       # &A[i*n+j], j starts at k+1
    leaq    (%r10,%rdx,8), %rbp      # &A[k*n+j]

    cmpq    $4, %rax
    jl      .Ljscalar

    vbroadcastsd %xmm0, %ymm1
.Ljvecloop:
    cmpq    $4, %rax
    jl      .Ljscalar
    vmovupd (%r11), %ymm2
    vmovupd (%rbp), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vsubpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11)
    addq    $32, %r11
    addq    $32, %rbp
    subq    $4, %rax
    jmp     .Ljvecloop

.Ljscalar:
    testq   %rax, %rax
    jle     .Lilnext
.Ljscalarloop:
    movsd   (%rbp), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   (%r11), %xmm3
    subsd   %xmm2, %xmm3
    movsd   %xmm3, (%r11)
    addq    $8, %r11
    addq    $8, %rbp
    decq    %rax
    jnz     .Ljscalarloop

.Lilnext:
    addq    %r8, %r9
    incq    %rcx
    jmp     .Liloop

.Lkdone:
    incq    %rbx
    jmp     .Lkloop

.Ldone:
    movq    %r15, %rax
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .section .rodata
    .align 32
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .text
    .size lu, .-lu
