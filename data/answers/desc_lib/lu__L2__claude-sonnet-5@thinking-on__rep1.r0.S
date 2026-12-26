# x86-64 AT&T syntax, SysV ABI
# long lu(long n, double *A, long *ipiv)
#
# Computes P*A = L*U with partial pivoting.
# L (unit lower triangular) and U (upper triangular) are stored
# in-place in A. ipiv[k] holds the row index that row k was
# interchanged with during step k. If a pivot column is
# identically zero at step k, ipiv[k] = k, the step is skipped
# (no interchange needed, no division/elimination), and the
# return value becomes k+1 (only for the first such k). If no
# such k occurs, the function returns 0.

.section .rodata
.align 16
ABSMASK:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

.section .text
.globl lu
.type lu,@function
lu:
    testq   %rdi, %rdi
    jle     .Lret0

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r8          # r8  = n
    movq    %rsi, %r9          # r9  = A
    movq    %rdx, %r10         # r10 = ipiv
    xorq    %r11, %r11         # r11 = k
    xorq    %rbx, %rbx         # rbx = ret (0 = not yet singular)
    movq    %r9, %r12          # r12 = row_k_ptr = &A[k*n]
    movq    %r8, %r13
    shlq    $3, %r13           # r13 = n*8 (row stride in bytes)

.Louter:
    cmpq    %r8, %r11
    jge     .Lepilogue

    # ---- find pivot: scan i = k .. n-1, column k ----
    movq    %r11, %rax
    shlq    $3, %rax
    leaq    (%r12,%rax), %r14   # r14 = &A[k][k]
    movsd   (%r14), %xmm0       # xmm0 = current best value (signed)
    movapd  %xmm0, %xmm1
    andpd   ABSMASK(%rip), %xmm1   # xmm1 = abs(best)
    movq    %r11, %r15          # r15 = best_idx
    movq    %r14, %rbp          # rbp = scan pointer
    movq    %r11, %rcx          # rcx = i

.Lscan:
    incq    %rcx
    cmpq    %rcx, %r8
    jle     .Lscandone
    addq    %r13, %rbp
    movsd   (%rbp), %xmm2
    movapd  %xmm2, %xmm3
    andpd   ABSMASK(%rip), %xmm3
    ucomisd %xmm1, %xmm3
    jbe     .Lscan
    movapd  %xmm3, %xmm1
    movapd  %xmm2, %xmm0
    movq    %rcx, %r15
    jmp     .Lscan

.Lscandone:
    movq    %r15, (%r10,%r11,8)    # ipiv[k] = best_idx

    xorpd   %xmm4, %xmm4
    ucomisd %xmm4, %xmm0
    jne     .Lnonzero

    # zero pivot column: nothing to interchange/eliminate
    testq   %rbx, %rbx
    jnz     .Lnextk
    leaq    1(%r11), %rbx
    jmp     .Lnextk

.Lnonzero:
    cmpq    %r11, %r15
    je      .Lnoswap

    movq    %r15, %rax
    imulq   %r8, %rax
    shlq    $3, %rax
    leaq    (%r9,%rax), %rdi     # rdi = row_best_ptr
    movq    %r12, %rsi           # rsi = row_k_ptr
    movq    %r8, %rcx
.Lswaploop:
    movsd   (%rsi), %xmm5
    movsd   (%rdi), %xmm6
    movsd   %xmm6, (%rsi)
    movsd   %xmm5, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lswaploop

.Lnoswap:
    # ---- elimination: rows i = k+1 .. n-1 ----
    movq    %r12, %rsi           # row_i accumulator
    movq    %r11, %rcx           # i counter
.Lelimouter:
    incq    %rcx
    cmpq    %rcx, %r8
    jle     .Lelimdone
    addq    %r13, %rsi

    movq    %r11, %rdx
    shlq    $3, %rdx
    leaq    (%rsi,%rdx), %rdi    # &A[i][k]
    movsd   (%rdi), %xmm2
    divsd   %xmm0, %xmm2         # xmm2 = A[i][k] / pivot
    movsd   %xmm2, (%rdi)        # store L_ik

    leaq    8(%rdi), %rdi         # &A[i][k+1]
    movq    %r11, %rdx
    incq    %rdx
    shlq    $3, %rdx
    leaq    (%r12,%rdx), %rax     # &A[k][k+1]

    movq    %r8, %rdx
    subq    %r11, %rdx
    decq    %rdx                   # length = n-k-1
    testq   %rdx, %rdx
    jle     .Lelimouter

.Linner:
    movsd   (%rax), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   (%rdi), %xmm4
    subsd   %xmm3, %xmm4
    movsd   %xmm4, (%rdi)
    addq    $8, %rax
    addq    $8, %rdi
    decq    %rdx
    jnz     .Linner
    jmp     .Lelimouter

.Lelimdone:
.Lnextk:
    incq    %r11
    addq    %r13, %r12
    jmp     .Louter

.Lepilogue:
    movq    %rbx, %rax
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Lret0:
    xorq    %rax, %rax
    ret

.size lu, .-lu
