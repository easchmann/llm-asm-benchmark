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
    # Start with i = k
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

    # Search from i = k+1 to n-1
    movq    %r15, %r8
    addq    $1, %r8         # r8 = i, start at k+1
    cmpq    %r12, %r8
    jge     .Lpivot_found

.Lfind_max:
    # r8 = i
    # Compute |A[i][k]|
    movq    %r8, %rdi
    imulq   %r12, %rdi
    addq    %r15, %rdi
    leaq    (, %rdi, 8), %rdi
    addq    %r13, %rdi
    movsd   (%rdi), %xmm0
    andpd   %xmm1, %xmm0    # xmm0 = |A[i][k]|
    
    # Check if |A[i][k]| > current max (strict greater, to keep smallest i)
    comisd  %xmm2, %xmm0
    jbe     .Lfind_max_next  # if |A[i][k]| <= max, keep current max
    
    # |A[i][k]| > max, update best
    movapd  %xmm0, %xmm2
    movq    %r8, %rbx
.Lfind_max_next:
    addq    $1, %r8
    cmpq    %r12, %r8
    jl      .Lfind_max
    jmp     .Lpivot_found

.Lpivot_found:
    # rbx = pivot row
    # Store ipiv[k] = rbx
    leaq    (%r14, %r15, 8), %rdi
    movq    %rbx, (%rdi)

    # Check if the pivot element A[rbx][k] is zero
    movq    %rbx, %rdi
    imulq   %r12, %rdi
    addq    %r15, %rdi
    leaq    (, %rdi, 8), %rdi
    addq    %r13, %rdi
    movsd   (%rdi), %xmm0
    
    # Compare with 0.0 (handles both +0.0 and -0.0)
    comisd  %xmm0, %xmm0
    je      .Lret_k_plus_1

    # Swap rows k and rbx if they are different
    cmpq    %r15, %rbx
    je      .Lno_swap

    # Swap all elements in rows k and rbx
    # j = 0 to n-1
    xorl    %edx, %edx

.Lswap_loop:
    # j = edx
    # Compute &A[k][j] = A + (k*n + j)*8
    movq    %r15, %r9
    imulq   %r12, %r9
    addq    %rdx, %r9
    leaq    (, %r9, 8), %r9
    addq    %r13, %r9
    
    # Compute &A[rbx][j] = A + (rbx*n + j)*8
    movq    %rbx, %r10
    imulq   %r12, %r10
    addq    %rdx, %r10
    leaq    (, %r10, 8), %r10
    addq    %r13, %r10
    
    # Swap A[k][j] and A[rbx][j]
    movsd   (%r9), %xmm0
    movsd   (%r10), %xmm3
    movsd   %xmm3, (%r9)
    movsd   %xmm0, (%r10)
    
    addq    $1, %rdx
    cmpq    %r12, %rdx
    jl      .Lswap_loop

.Lno_swap:
    # Now A[k][k] is the pivot (after possible swap)
    # Load A[k][k]
    movq    %r15, %rdi
    imulq   %r12, %rdi
    addq    %r15, %rdi
    leaq    (, %rdi, 8), %rdi
    addq    %r13, %rdi
    movsd   (%rdi), %xmm4    # xmm4 = A[k][k] = pivot

    # Elimination: for i = k+1 to n-1
    movq    %r15, %r8
    addq    $1, %r8          # r8 = i, start at k+1

.Lelim_i_loop:
    cmpq    %r12, %r8
    jge     .Lnext_k         # if i >= n, done with elimination for this k
    
    # i = r8
    # Compute &A[i][k]
    movq    %r8, %r9
    imulq   %r12, %r9
    addq    %r15, %r9
    leaq    (, %r9, 8), %r9
    addq    %r13, %r9
    
    # Load A[i][k]
    movsd   (%r9), %xmm0
    
    # Compute factor = A[i][k] / A[k][k]
    divsd   %xmm4, %xmm0     # xmm0 = factor
    
    # Store factor as L[i][k] (i > k)
    movsd   %xmm0, (%r9)
    
    # Now update row i from column k+1 to n-1:
    # A[i][j] -= factor * A[k][j]
    movq    %r15, %r10
    addq    $1, %r10         # r10 = j, start at k+1

.Lelim_j_loop:
    cmpq    %r12, %r10
    jge     .Lelim_next_i    # if j >= n, done with this i
    
    # Compute &A[i][j]
    movq    %r8, %r11
    imulq   %r12, %r11
    addq    %r10, %r11
    leaq    (, %r11, 8), %r11
    addq    %r13, %r11
    
    # Compute &A[k][j]
    movq    %r15, %rdx
    imulq   %r12, %rdx
    addq    %r10, %rdx
    leaq    (, %rdx, 8), %rdx
    addq    %r13, %rdx
    
    # Load A[k][j]
    movsd   (%rdx), %xmm2
    
    # Compute factor * A[k][j]
    mulsd   %xmm0, %xmm2     # xmm2 = factor * A[k][j]
    
    # Load A[i][j]
    movsd   (%r11), %xmm3
    
    # A[i][j] -= factor * A[k][j]
    subsd   %xmm2, %xmm3
    
    # Store result
    movsd   %xmm3, (%r11)
    
    addq    $1, %r10
    jmp     .Lelim_j_loop

.Lelim_next_i:
    addq    $1, %r8
    jmp     .Lelim_i_loop

.Lnext_k:
    addq    $1, %rax         # k = k + 1
    cmpq    %r12, %rax
    jge     .Lret_zero       # if k >= n, done
    jmp     .Lmain_loop

.Lret_zero:
    xorl    %eax, %eax       # return 0

.Lret_k_plus_1:
    movq    %r15, %rax       # return k + 1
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
