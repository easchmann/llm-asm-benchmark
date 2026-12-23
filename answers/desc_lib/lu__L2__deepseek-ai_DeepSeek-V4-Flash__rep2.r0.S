    .text
    .globl lu
lu:
    # System V calling convention: rdi = n, rsi = A, rdx = ipiv
    # Preserve callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = A
    movq %rdx, %r14        # r14 = ipiv

    xorl %r15d, %r15d      # r15 = k (loop index)
    xorl %ebx, %ebx        # rbx = result (0 if no zero pivot)

lu_outer_loop:
    cmpq %r12, %r15        # if k >= n, done
    jge lu_done

    # Find pivot: max |A[i*n + k]| for i >= k
    movq %r15, %r8         # r8 = i (candidate)
    movq %r8, %r9          # r9 = pivot_index = k
    # Compute A[k*n + k] address
    movq %r12, %rax        # rax = n
    imulq %r15, %rax       # rax = k*n
    addq %r15, %rax        # rax = k*n + k
    leaq (%r13,%rax,8), %r10  # r10 = &A[k*n + k]
    vmovsd (%r10), %xmm0   # xmm0 = current max_abs = |A[k][k]|
    vandpd %xmm0, %xmm0, %xmm1  # absolute value (works for non-negative)
    # Actually, let's use a variant: force positive using AND with 0x7fffffffffffffff
    movq $0x7fffffffffffffff, %rax
    vmovq %rax, %xmm2
    vandpd %xmm2, %xmm0, %xmm0   # xmm0 = |A[k][k]|

    movq %r15, %r8         # i = k
    incq %r8               # i = k+1 (start search from next)
    cmpq %r12, %r8
    jge pivot_found

pivot_loop:
    # compute A[i*n + k]
    movq %r12, %rax
    imulq %r8, %rax        # rax = i*n
    addq %r15, %rax        # rax = i*n + k
    leaq (%r13,%rax,8), %r10
    vmovsd (%r10), %xmm1
    # abs
    vandpd %xmm2, %xmm1, %xmm1
    # compare
    vcomisd %xmm1, %xmm0
    jae pivot_next
    # new max
    vmovapd %xmm1, %xmm0
    movq %r8, %r9          # pivot_index = i
pivot_next:
    incq %r8
    cmpq %r12, %r8
    jl pivot_loop

pivot_found:
    # Store ipiv[k] = pivot_index
    movq %r9, (%r14,%r15,8)

    # Check if pivot is zero
    movq %r12, %rax
    imulq %r9, %rax        # rax = pivot_index * n
    addq %r15, %rax        # rax = pivot_index*n + k
    leaq (%r13,%rax,8), %r10
    vmovsd (%r10), %xmm0
    vxorpd %xmm1, %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jne pivot_nonzero

    # Pivot is zero: set result = k+1 if not already set
    cmpq $0, %rbx
    jne skip_set_result
    leaq 1(%r15), %rbx     # result = k+1

skip_set_result:
    # Continue factorization (skip interchange and elimination)
    incq %r15
    jmp lu_outer_loop

pivot_nonzero:
    # Perform row interchange if needed
    cmpq %r15, %r9
    je no_swap

    # Swap rows k and pivot_index
    movq %r12, %rax        # rax = n
    imulq %r15, %rax       # rax = k*n
    imulq %r9, %rcx        # rcx = pivot_index*n
    # Actually compute both addresses
    movq %r12, %rax
    imulq %r15, %rax       # rax = k*n
    movq %r12, %rcx
    imulq %r9, %rcx        # rcx = pivot*n
    # rsi points to row k, rdi to row pivot (use other registers)
    movq %r13, %rsi
    addq %rax, %rsi        # rsi = &A[k*n]
    movq %r13, %rdi
    addq %rcx, %rdi        # rdi = &A[pivot*n]
    # swap n doubles between the two rows
    xorl %eax, %eax        # col index = 0
swap_loop:
    cmpq %r12, %rax
    jge swap_done
    vmovsd (%rsi,%rax,8), %xmm0
    vmovsd (%rdi,%rax,8), %xmm1
    vmovsd %xmm1, (%rsi,%rax,8)
    vmovsd %xmm0, (%rdi,%rax,8)
    incq %rax
    jmp swap_loop
swap_done:
no_swap:

    # Compute L and U for column k
    # First, compute multipliers for rows i > k
    # r15 = k, r12 = n, r13 = A
    # Compute A[k*n + k] still in xmm0 (pivot), we need it later
    # Actually we lost it after swap; recompute
    movq %r12, %rax
    imulq %r15, %rax
    addq %r15, %rax
    leaq (%r13,%rax,8), %r10
    vmovsd (%r10), %xmm0   # pivot = A[k][k]

    # For i = k+1 to n-1:
    #   L[i][k] = A[i][k] / pivot
    #   for j = k+1 to n-1:
    #       A[i][j] -= L[i][k] * A[k][j]
    movq %r15, %r8         # i = k
    incq %r8               # i = k+1
    cmpq %r12, %r8
    jge elimination_done

elimination_loop_i:
    # compute address of A[i*n + k]
    movq %r12, %rax
    imulq %r8, %rax
    addq %r15, %rax
    leaq (%r13,%rax,8), %r10
    vmovsd (%r10), %xmm1
    vdivsd %xmm0, %xmm1, %xmm1   # xmm1 = L[i][k]
    vmovsd %xmm1, (%r10)         # store L[i][k]

    # Now update row i from column k+1 to n-1
    # It may be empty if k+1 >= n
    movq %r15, %rax
    incq %rax                  # j = k+1
    cmpq %r12, %rax
    jge next_i

    # compute base row k and row i offsets for j loop
    movq %r12, %rcx
    imulq %r15, %rcx           # rcx = k*n
    movq %r12, %rdx
    imulq %r8, %rdx            # rdx = i*n
    # address = A + (i*n + j)*8 = A + (rdx+j)*8
    # likewise for A[k*n + j] = A + (rcx+j)*8

update_j_loop:
    # compute A[i*n + j] -= L * A[k*n + j]
    leaq (%r13,%rdx,8), %r10   # base for row i
    leaq (%r13,%rcx,8), %r11   # base for row k
    # j is in rax
    vmovsd (%r10,%rax,8), %xmm2
    vmovsd (%r11,%rax,8), %xmm3
    vmulpd %xmm1, %xmm3, %xmm3
    vsubpd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r10,%rax,8)
    incq %rax
    cmpq %r12, %rax
    jl update_j_loop

next_i:
    incq %r8
    cmpq %r12, %r8
    jl elimination_loop_i

elimination_done:
    incq %r15
    jmp lu_outer_loop

lu_done:
    movq %rbx, %rax        # return value
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
