	.text
	.globl lu
	.p2align 4

# lu(long n, double *A, long *ipiv)
# System V: rdi=n, rsi=A, rdx=ipiv
# Returns: k+1 for first singular column k, or 0.

lu:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %rbx

    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = A
    movq    %rdx, %r14          # r14 = ipiv

    # If n <= 0, return 0
    testq   %r12, %r12
    jle     .Lret_zero

    xorl    %eax, %eax          # return value = 0 initially
    movq    %rax, %r9           # r9 = k (current column)

    # r15 = n (copy for inner loops)
    movq    %r12, %r15

.Louter:
    # k = r9, check k < n
    cmpq    %r15, %r9
    jge     .Ldone

    # Compute base address for column k: we need A[i][k] for various i
    # Start by finding the pivot row p >= k with max |A[i][k]|
    
    # Load A[k][k] first
    movq    %r9, %rax
    imulq   %r15, %rax          # rax = k * n
    addq    %r9, %rax           # rax = k*n + k (index in array)
    salq    $3, %rax            # multiply by 8 for bytes
    addq    %r13, %rax          # rax = &A[k][k]
    
    movsd   (%rax), %xmm0       # xmm0 = A[k][k]
    
    # Compute |A[k][k]|
    movsd   %xmm0, %xmm1
    # Use sign mask: AND with 0x7FFFFFFFFFFFFFFF
    movabsq $0x7FFFFFFFFFFFFFFF, %rcx
    movq    %rcx, %xmm2
    andpd   %xmm2, %xmm1        # xmm1 = |A[k][k]|
    
    movsd   %xmm1, %xmm3        # xmm3 = current max abs
    movq    %r9, %r10           # r10 = best row index = k

    # Search for larger pivot from k+1 to n-1
    lea     1(%r9), %rax        # i = k+1
    cmpq    %r15, %rax
    jge     .Lfound_pivot

.Lfind_pivot:
    # rax = i
    movq    %rax, %rcx
    imulq   %r15, %rcx          # rcx = i * n
    addq    %r9, %rcx           # rcx = i*n + k
    salq    $3, %rcx
    addq    %r13, %rcx          # rcx = &A[i][k]
    
    movsd   (%rcx), %xmm4       # xmm4 = A[i][k]
    movsd   %xmm4, %xmm5
    andpd   %xmm2, %xmm5        # xmm5 = |A[i][k]|
    
    # Compare xmm5 > xmm3?
    ucomisd %xmm3, %xmm5
    jbe     .Lnext_pivot_row
    
    # New best pivot
    movsd   %xmm5, %xmm3        # update max
    movq    %rax, %r10          # r10 = i

.Lnext_pivot_row:
    incq    %rax
    cmpq    %r15, %rax
    jl      .Lfind_pivot

.Lfound_pivot:
    # r10 = pivot row p
    # xmm3 = |A[p][k]|
    # Store ipiv[k] = p
    movq    %r10, (%r14,%r9,8)
    
    # Check if pivot is zero
    xorpd   %xmm5, %xmm5
    ucomisd %xmm3, %xmm5        # compare 0.0 with xmm3
    ja      .Lpivot_nonzero
    
    # Pivot is zero: return k+1
    lea     1(%r9), %rax
    jmp     .Lepilogue

.Lpivot_nonzero:
    # Get the actual pivot value A[p][k]
    movq    %r10, %rax
    imulq   %r15, %rax
    addq    %r9, %rax
    salq    $3, %rax
    addq    %r13, %rax
    movsd   (%rax), %xmm0       # xmm0 = A[p][k] (the pivot value)

    # If p != k, swap rows k and p from column k to n-1
    cmpq    %r9, %r10
    je      .Lno_swap

    # Swap: count = n - k
    movq    %r9, %rax
    subq    %rax, %r15
    movq    %r15, %r11          # r11 = n - k (count)
    
    # Address of A[k][k]
    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    salq    $3, %rax
    addq    %r13, %rax
    movq    %rax, %r14          # r14 = &A[k][k]  (temporarily, we saved ipiv in r14... wait, ipiv is in r14!)
    # Oops! r14 is ipiv. Let me reorganize registers.

    # Let me restart with better register allocation.
    jmp .Lbad

    # I need to redo this with proper register management.
    # Let me restart the entire function with careful register planning.

.Lbad:
    .

# I'll rewrite the whole thing properly.

	.text
	.globl lu
	.p2align 4

lu:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %rbx

    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = A
    movq    %rdx, %r14          # r14 = ipiv

    testq   %r12, %r12
    jle     .Lret_zero

    xorl    %eax, %eax
    movq    %rax, %r9           # r9 = k

.Louter:
    cmpq    %r12, %r9
    jge     .Ldone

    # Find pivot row p >= k with max |A[i][k]|
    # Start with i=k
    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    salq    $3, %rax
    addq    %r13, %rax
    movsd   (%rax), %xmm0       # A[k][k]
    movsd   %xmm0, %xmm1
    movabsq $0x7FFFFFFFFFFFFFFF, %rcx
    movq    %rcx, %xmm2
    andpd   %xmm2, %xmm1
    movsd   %xmm1, %xmm3        # max_abs
    movq    %r9, %r10           # p = k

    lea     1(%r9), %rax
    cmpq    %r12, %rax
    jge     .Lfound_pivot

.Lfind_pivot:
    movq    %rax, %rcx
    imulq   %r12, %rcx
    addq    %r9, %rcx
    salq    $3, %rcx
    addq    %r13, %rcx
    movsd   (%rcx), %xmm4
    movsd   %xmm4, %xmm5
    andpd   %xmm2, %xmm5
    ucomisd %xmm3, %xmm5
    jbe     .Lnext_pv
    movsd   %xmm5, %xmm3
    movq    %rax, %r10

.Lnext_pv:
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lfind_pivot

.Lfound_pivot:
    movq    %r10, (%r14,%r9,8)  # ipiv[k] = p

    # Check if pivot zero
    xorpd   %xmm5, %xmm5
    ucomisd %xmm3, %xmm5
    ja      .Lpivot_nonzero
    lea     1(%r9), %rax
    jmp     .Lepilogue

.Lpivot_nonzero:
    # Get A[p][k]
    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    salq    $3, %rax
    addq    %r13, %rax
    movsd   (%rax), %xmm6       # pivot value

    # Swap rows k and p if p != k
    cmpq    %r9, %r10
    je      .Lno_swap

    # Count = n - k
    subq    %r9, %r12
    movq    %r12, %r11

    # &A[k][k]
    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    salq    $3, %rax
    addq    %r13, %rax
    movq    %rax, %rbx          # rbx = &A[k][k]

    # &A[p][k]
    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    salq    $3, %rax
    addq    %r13, %rax

.Lswap_loop:
    movsd   (%rbx), %xmm7
    movsd   (%rax), %xmm0
    movsd   %xmm7, (%rax)
    movsd   %xmm0, (%rbx)
    addq    $8, %rbx
    addq    $8, %rax
    decq    %r11
    jg      .Lswap_loop

.Lno_swap:
    # After swap, A[k][k] is the pivot. Reload it.
    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    salq    $3, %rax
    addq    %r13, %rax
    movsd   (%rax), %xmm6       # pivot = A[k][k]

    # Elimination: for i = k+1 to n-1
    lea     1(%r9), %r10
    cmpq    %r12, %r10
    jge     .Lnext_k

.Linner_i:
    # i = r10
    # &A[i][k]
    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r9, %rax
    salq    $3, %rax
    addq    %r13, %rax
    movsd   (%rax), %xmm7       # A[i][k]

    # A[i][k] /= pivot
    divsd   %xmm6, %xmm7
    movsd   %xmm7, (%rax)

    # j = k+1 to n-1
    lea     1(%r9), %r11
    cmpq    %r12, %r11
    jge     .Lnext_i

    # &A[k][k+1]
    movq    %r9, %rcx
    imulq   %r12, %rcx
    addq    %r9, %rcx
    salq    $3, %rcx
    addq    %r13, %rcx
    addq    $8, %rcx            # rcx = &A[k][k+1]

    # rax = &A[i][k], advance to &A[i][k+1]
    addq    $8, %rax

.Linner_j:
    movsd   (%rcx), %xmm0       # A[k][j]
    mulsd   %xmm7, %xmm0        # A[i][k] * A[k][j]
    movsd   (%rax), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)
    addq    $8, %rax
    addq    $8, %rcx
    incq    %r11
    cmpq    %r12, %r11
    jl      .Linner_j

.Lnext_i:
    incq    %r10
    cmpq    %r12, %r10
    jl      .Linner_i

.Lnext_k:
    incq    %r9
    jmp     .Louter

.Ldone:
    xorq    %rax, %rax

.Lepilogue:
    popq    %rbx
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.Lret_zero:
    xorq    %rax, %rax
    popq    %rbx
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

	.section .note.GNU-stack,"",@progbits
