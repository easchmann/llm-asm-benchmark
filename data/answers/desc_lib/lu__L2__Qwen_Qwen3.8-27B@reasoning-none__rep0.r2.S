# x86-64 Linux, System V ABI
# long lu(long n, double *A, long *ipiv)
#
# %rdi = n, %rsi = A, %rdx = ipiv
# Returns in %rax: k+1 for first zero pivot at step k, or 0.

    .globl lu
    .type lu, @function

    .section .rodata
    .align 8
.Lsign_mask:
    .quad 0x7FFFFFFFFFFFFFFF  # sign mask for double (clear bit 63)
    .section .text

lu:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = A
    movq    %rdx, %r14      # r14 = ipiv

    testq   %r12, %r12
    je      .Lret_zero

    # Preload sign mask into xmm1 for reuse
    movdqa  .Lsign_mask, %xmm1

    xorl    %eax, %eax      # k = 0

.Lmain_loop:
    # %rax = k
    movq    %rax, %r15      # r15 = k

    # Find pivot: max |A[i][k]| for i = k..n-1, smallest i with max
    movq    %r15, %rbx      # rbx = best row, start at k

    # Compute |A[k][k]| for initial best
    movq    %r15, %rdi
    imulq   %r12, %rdi
    addq    %r15, %rdi
    leaq    (, %rdi, 8), %rdi
    addq    %r13, %rdi
    movsd   (%rdi), %xmm0
    andpd   %xmm1, %xmm0    # xmm0 = |A[k][k]|
    movapd  %xmm0, %xmm2    # xmm2 = current max abs

    movq    %r15, %r8       # r8 = i, start at k+1
    addq    $1, %r8
    cmpq    %r12, %r8
    jge     .Lpivot_found

.Lfind_max:
    # r8 = i
    movq    %r8, %rdi
    imulq   %r12, %rdi
    addq    %r15, %rdi
    leaq    (, %rdi, 8), %rdi
    addq    %r13, %rdi
    movsd   (%rdi), %xmm0
    andpd   %xmm1, %xmm0    # xmm0 = |A[i][k]|
    comisd  %xmm2, %xmm0
    jae     .Lfind_max_next  # if |A[i][k]| <= max, keep current max (smallest i)
    # |A[i][k]| > max
    movapd  %xmm0, %xmm2
    movq    %r8, %rbx
.Lfind_max_next:
    addq    $1, %r8
    cmpq    %r12, %r8
    jl      .Lfind_max
    jmp     .Lpivot_found

.Lpivot_found:
    # rbx = pivot row
    # ipiv[k] = rbx
    leaq    (%r14, %r15, 8), %rdi
    movq    %rbx, (%rdi)

    # Check if A[rbx][k] == 0
    movq    %rbx, %rdi
    imulq   %r12, %rdi
    addq    %r15, %rdi
    leaq    (, %rdi, 8), %rdi
    addq    %r13, %rdi
    movsd   (%rdi), %xmm0

    # Compare with 0.0
    comisd  %xmm0, %xmm0    # if xmm0 == 0, ZF=1 (also handles -0.0)
    je      .Lret_k_plus_1

    # Swap rows k and rbx if different
    cmpq    %r15, %rbx
    je      .Lno_swap

    xorl    %edx, %edx      # j = 0

.Lswap_loop:
    # j = edx
    # &A[k][j]
    movq    %r15, %r9
    imulq   %r12, %r9
    addq    %rdx, %r9
    leaq    (, %r9, 8), %r9
    addq    %r13, %r9

    # &A[rbx][j]
    movq    %rbx, %r10
    imulq   %r12, %r10
    addq    %rdx, %r10
    leaq    (, %r10, 8), %r10
    addq    %r13, %r10

    # Swap
    movsd   (%r9), %xmm0
    movsd   (%r10), %xmm3
    movsd   %xmm3, (%r9)
    movsd   %xmm0, (%r10)

    addq    $1, %rdx
    cmpq    %r12, %rdx
    jl      .Lswap_loop

.Lno_swap:
    # Elimination
    # Load A[k][k]
    movq    %r15, %rdi
    imulq   %r12, %rdi
    addq    %r15, %rdi
    leaq    (, %rdi, 8), %rdi
    addq    %r13, %rdi
    movsd   (%rdi), %xmm4    # xmm4 = A[k][k]

    movq    %r15, %r8
    addq    $1, %r8          # r8 = i = k+1

.Lelim_i_loop:
    cmpq    %r12, %r8
    jge     .Lnext_k

    # i = r8
    # &A[i][k]
    movq    %r8, %r9
    imulq   %r12, %r9
    addq    %r15, %r9
    leaq    (, %r9, 8), %r9
    addq    %r13, %r9
    movsd   (%r9), %xmm0     # xmm0 = A[i][k]

    # factor = A[i][k] / A[k][k]
    movsd   %xmm0, %xmm5     # save original A[i][k] in xmm5? No, we'll overwrite
    # Actually: factor = A[i][k] / A[k][k]
    divsd   %xmm4, %xmm0     # xmm0 = factor
    movsd   %xmm0, (%r9)    # A[i][k] = factor

    # Inner loop: j = k+1 to n-1
    movq    %r15, %r10
    addq    $1, %r10         # r10 = j = k+1

.Lelim_j_loop:
    cmpq    %r12, %r10
    jge     .Lelim_next_i

    # &A[i][j]
    movq    %r8, %r11
    imulq   %r12, %r11
    addq    %r10, %r11
    leaq    (, %r11, 8), %r11
    addq    %r13, %r11

    # &A[k][j]
    movq    %r15, %rdx
    imulq   %r12, %rdx
    addq    %r10, %rdx
    leaq    (, %rdx, 8), %rdx
    addq    %r13, %rdx

    # A[i][j] -= factor * A[k][j]
    movsd   (%rdx), %xmm2
    mulsd   %xmm0, %xmm2     # xmm2 = factor * A[k][j]
    movsd   (%r11), %xmm3
    subsd   %xmm2, %xmm3
    movsd   %xmm3, (%r11)

    addq    $1, %r10
    jmp     .Lelim_j_loop

.Lelim_next_i:
    addq    $1, %r8
    jmp     .Lelim_i_loop

.Lnext_k:
    addq    $1, %rax
    cmpq    %r12, %rax
    jge     .Lret_zero
    jmp     .Lmain_loop

.Lret_zero:
    xorl    %eax, %eax

.Lret_k_plus_1:
    movq    %r15, %rax
    addq    $1, %rax

.Lepilogue:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size lu, .-lu
