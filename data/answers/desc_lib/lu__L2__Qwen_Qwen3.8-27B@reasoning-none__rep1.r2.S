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
    movq    %rsp, %rbp

    # Arguments
    movq    %rdi, %r12         # r12 = n
    movq    %rsi, %r13         # r13 = A
    movq    %rdx, %r14         # r14 = ipiv

    # Row stride in bytes
    movq    %r12, %r15
    salq    $3, %r15           # r15 = n * 8

    # Check n
    testq   %r12, %r12
    jle     .Ldone

    xorl    %eax, %eax
    movq    %rax, %r9          # r9 = k = 0
    movq    %r12, %rbx         # rbx = n (copy)

.Louter:
    cmpq    %rbx, %r9
    jge     .Ldone

    # k = r9
    # Compute address of A[k][k]
    movq    %r9, %rax
    imulq   %rbx, %rax         # rax = k * n
    addq    %r9, %rax          # rax = k*n + k
    salq    $3, %rax           # rax = 8*(k*n+k)
    addq    %r13, %rax         # rax = &A[k][k]

    # Load A[k][k] and compute its absolute value
    movsd   (%rax), %xmm0
    movabsq $0x7FFFFFFFFFFFFFFF, %rcx
    movq    %rcx, %xmm1        # xmm1 = sign mask
    movsd   %xmm0, %xmm2
    andpd   %xmm1, %xmm2       # xmm2 = |A[k][k]|

    movsd   %xmm2, %xmm3       # xmm3 = current max |value|
    movq    %r9, %r10          # r10 = best index = k

    lea     1(%r9), %rax       # i = k+1
    cmpq    %rbx, %rax
    jge     .Lfound_pivot

.Lfind_pivot:
    # rax = i (current row)
    movq    %rax, %rcx
    imulq   %rbx, %rcx         # rcx = i * n
    addq    %r9, %rcx          # rcx = i*n + k
    salq    $3, %rcx           # rcx = 8*(i*n+k)
    addq    %r13, %rcx         # rcx = &A[i][k]

    movsd   (%rcx), %xmm2
    movsd   %xmm2, %xmm4
    andpd   %xmm1, %xmm4       # xmm4 = |A[i][k]|

    ucomisd %xmm3, %xmm4
    jbe     .Lnext_row

    movq    %rax, %r10         # r10 = best index
    movsd   %xmm4, %xmm3       # xmm3 = new max

.Lnext_row:
    incq    %rax
    cmpq    %rbx, %rax
    jl      .Lfind_pivot

.Lfound_pivot:
    # r10 = pivot index p
    # xmm3 = |A[p][k]|
    # Store ipiv[k] = p
    movq    %r10, (%r14,%r9,8)

    # Check if pivot is zero
    xorpd   %xmm4, %xmm4
    ucomisd %xmm3, %xmm4       # Compare 0 with xmm3
    ja      .Lpivot_nonzero

    # Pivot is zero: return k+1
    lea     1(%r9), %rax
    jmp     .Lepilogue

.Lpivot_nonzero:
    # Need to get the actual pivot value A[p][k] (not just abs)
    # Recompute address of A[p][k]
    movq    %r10, %rax
    imulq   %rbx, %rax         # rax = p * n
    addq    %r9, %rax          # rax = p*n + k
    salq    $3, %rax           # rax = 8*(p*n+k)
    addq    %r13, %rax         # rax = &A[p][k]
    movsd   (%rax), %xmm2      # xmm2 = A[p][k] (the pivot value)

    # Swap rows k and p from column k to n-1
    cmpq    %r9, %r10
    je      .Lno_swap

    # Count = n - k
    lea     (%rbx,%r9), %rax
    negq    %r9
    addq    %rbx, %rax         # rax = n - k
    movq    %rax, %r11         # r11 = count
    negq    %r9                # r9 = k again

    # Address of A[k][k]
    movq    %r9, %rax
    imulq   %rbx, %rax
    addq    %r9, %rax
    salq    $3, %rax
    addq    %r13, %rax         # rax = &A[k][k]
    movq    %rax, %r15         # r15 = ptr to row k, col k

    # Address of A[p][k]
    movq    %r10, %rcx
    imulq   %rbx, %rcx
    addq    %r9, %rcx
    salq    $3, %rcx
    addq    %r13, %rcx         # rcx = &A[p][k]

.Lswap_loop:
    movsd   (%r15), %xmm0
    movsd   (%rcx), %xmm1
    movsd   %xmm0, (%rcx)
    movsd   %xmm1, (%r15)
    addq    $8, %r15
    addq    $8, %rcx
    decq    %r11
    jg      .Lswap_loop

.Lno_swap:
    # After swap, A[k][k] is the pivot. Load it.
    # Address of A[k][k]
    movq    %r9, %rax
    imulq   %rbx, %rax
    addq    %r9, %rax
    salq    $3, %rax
    addq    %r13, %rax
    movsd   (%rax), %xmm2      # xmm2 = A[k][k] = pivot

    # Elimination: for i = k+1 to n-1
    lea     1(%r9), %r10
    cmpq    %rbx, %r10
    jge     .Lnext_k

.Linner_i:
    # r10 = i
    # Address of A[i][k]
    movq    %r10, %rax
    imulq   %rbx, %rax
    addq    %r9, %rax
    salq    $3, %rax
    addq    %r13, %rax         # rax = &A[i][k]

    # A[i][k] /= pivot
    movsd   (%rax), %xmm3
    divsd   %xmm2, %xmm3       # xmm3 = A[i][k] / pivot
    movsd   %xmm3, (%rax)

    # j loop: from k+1 to n-1
    lea     1(%r9), %r11
    cmpq    %rbx, %r11
    jge     .Lnext_i

    # Address of A[k][k+1]
    movq    %r9, %rcx
    imulq   %rbx, %rcx
    addq    %r9, %rcx
    salq    $3, %rcx
    addq    %r13, %rcx
    addq    $8, %rcx           # rcx = &A[k][k+1]

    # rax currently points to A[i][k], advance to A[i][k+1]
    addq    $8, %rax           # rax = &A[i][k+1]

.Linner_j:
    # A[i][j] -= A[i][k] * A[k][j]
    movsd   (%rcx), %xmm1      # xmm1 = A[k][j]
    mulsd   %xmm3, %xmm1       # xmm1 = A[i][k] * A[k][j]
    movsd   (%rax), %xmm4
    subsd   %xmm1, %xmm4
    movsd   %xmm4, (%rax)

    addq    $8, %rax
    addq    $8, %rcx
    incq    %r11
    cmpq    %rbx, %r11
    jl      .Linner_j

.Lnext_i:
    incq    %r10
    cmpq    %rbx, %r10
    jl      .Linner_i

.Lnext_k:
    incq    %r9
    jmp     .Louter

.Ldone:
    xorq    %rax, %rax

.Lepilogue:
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
