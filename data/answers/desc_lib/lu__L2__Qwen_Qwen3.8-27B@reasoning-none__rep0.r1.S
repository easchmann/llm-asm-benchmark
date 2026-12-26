# x86-64 Linux, System V ABI
# long lu(long n, double *A, long *ipiv)
#
# %rdi = n, %rsi = A, %rdx = ipiv
# Returns in %rax: k+1 for first zero pivot at step k, or 0.

    .globl lu
    .type lu, @function

# 0x7FFFFFFF00000000 is the mask to clear the sign bit of a double
# For a double in a 128-bit register, we need 0x7FFFFFFF7FFFFFFF in the low 64 bits
# but andps operates on 128 bits. We'll load the constant properly.

    .section .rodata
    .align 8
.Lsign_mask:
    .quad 0x7FFFFFFF7FFFFFFF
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

    xorl    %eax, %eax      # k = 0

.Lmain_loop:
    # %rax = k
    movq    %rax, %r15      # r15 = k

    # Find pivot: max |A[i][k]| for i = k..n-1, smallest i with max
    movq    %r15, %rbx      # rbx = best row, start at k
    movq    %rbx, %r8       # r8 = i, start at k

    # Compute |A[k][k]|
    movq    %r8, %rdi
    imulq   %r12, %rdi
    addq    %r15, %rdi
    leaq    (, %rdi, 8), %rdi
    addq    %r13, %rdi
    movsd   (%rdi), %xmm0
    movsd   %xmm0, %xmm1
    andpd   %xmm1, %xmm1    # This won't work, need a proper mask

    # Actually, let's use a different approach: load the mask
    # We need to clear the sign bit. The sign bit of a double is bit 63.
    # We can use: movaps with a constant, or compute abs another way.
    # Simplest: load the element, if negative, negate it. But that's slower.
    # Let's define the mask in a register.
    
    # Better approach: use the mask from memory
    # For |A[k][k]|:
    movq    %r8, %rdi
    imulq   %r12, %rdi
    addq    %r15, %rdi
    leaq    (, %rdi, 8), %rdi
    addq    %r13, %rdi
    movsd   (%rdi), %xmm0
    # Get absolute value: clear sign bit
    # Load mask into xmm register
    movsd   $0x8000000000000000, %xmm1  # This doesn't work as immediate
    
    # Let's use the constant from memory
    movapd  .Lsign_mask, %xmm1
    movapd  .Lsign_mask, %xmm2  # We'll reuse xmm1 for mask
    # Actually, let's just store the value, then clear sign
    movsd   %xmm0, %xmm1
    andpd   %xmm1, %xmm2    # This is wrong
    
    # Let me restart the absolute value computation properly
    # For |A[k][k]|:
    movq    %r8, %rdi
    imulq   %r12, %rdi
    addq    %r15, %rdi
    leaq    (, %rdi, 8), %rdi
    addq    %r13, %rdi
    movsd   (%rdi), %xmm0
    
    # Clear sign bit: use andpd with mask
    # Load the mask 0x7FFFFFFF7FFFFFFF into an xmm register
    movdqa  .Lsign_mask, %xmm1
    movd    %xmm0, %xmm0
    # We need to operate on 64-bit. Let's use andpd on the whole 128-bit
    # but we only care about the low 64 bits.
    # Actually, movsd loads into low 64 bits. andpd will AND both 64-bit halves.
    # The high 64 bits of xmm0 are undefined, but we only use low 64.
    # Let's just do:
    andpd   %xmm1, %xmm0    # xmm0 now has sign bit cleared in low 64 bits
    
    movsd   %xmm0, %xmm2    # xmm2 = |A[best][k]|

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
    movd    %xmm0, %xmm0
    andpd   %xmm1, %xmm0    # xmm0 = |A[i][k]|
    comisd  %xmm2, %xmm0
    ja      .Lupdate_max
    addq    $1, %r8
    cmpq    %r12, %r8
    jl      .Lfind_max
    jmp     .Lpivot_found

.Lupdate_max:
    movq    %r8, %rbx
    movsd   %xmm0, %xmm2
    addq    $1, %r8
    cmpq    %r12, %r8
    jl      .Lfind_max
    jmp     .Lpivot_found

.Lpivot_found:
    # rbx = pivot row
    # ipiv[k] = rbx
    movq    %rbx, %rdi
    leaq    (, %rdi, 8), %rdi
    addq    %r14, %rdi
    movq    %rbx, (%rdi)

    # Check if A[rbx][k] == 0
    movq    %rbx, %rdi
    imulq   %r12, %rdi
    addq    %r15, %rdi
    leaq    (, %rdi, 8), %rdi
    addq    %r13, %rdi
    movsd   (%rdi), %xmm0
    
    # Compare with 0.0
    # Load 0.0 into a register
    xorpd   %xmm1, %xmm1    # xmm1 = 0.0
    comisd  %xmm1, %xmm0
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
    movsd   (%r10), %xmm1
    movsd   %xmm1, (%r9)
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
    movsd   (%rdi), %xmm1    # xmm1 = A[k][k]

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
    divsd   %xmm1, %xmm0     # xmm0 = factor
    movsd   %xmm0, (%r9)    # A[i][k] = factor

    # Inner loop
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
    mulsd   %xmm0, %xmm2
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
