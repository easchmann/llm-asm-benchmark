    .text
    .globl lu
lu:
    # System V: rdi=n, rsi=A, rdx=ipiv
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rsi       # save A
    pushq %rdx       # save ipiv
    pushq %rdi       # save n

    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = A
    movq %rdx, %r14        # r14 = ipiv
    xorl %r15d, %r15d      # r15 = k
    xorl %ebx, %ebx        # rbx = result (0 initially)

lu_outer:
    cmpq %r12, %r15
    jge lu_done

    # Find pivot: max |A[i*n+k]| for i >= k
    movq %r15, %r8         # r8 = i
    movq %r8, %r9          # r9 = pivot_index
    
    # Compute address of A[k*n+k]
    movq %r12, %rax
    imulq %r15, %rax
    addq %r15, %rax
    leaq (%r13,%rax,8), %r10
    
    # Load A[k][k] and take absolute value
    movsd (%r10), %xmm0
    movq $0x7fffffffffffffff, %rax
    movq %rax, %xmm1
    andpd %xmm1, %xmm0     # xmm0 = |A[k][k]|
    
    # Search for max in column k
    movq %r15, %r8
    incq %r8               # i = k+1
    cmpq %r12, %r8
    jge pivot_found

pivot_loop:
    # Compute A[i*n+k] address
    movq %r12, %rax
    imulq %r8, %rax
    addq %r15, %rax
    leaq (%r13,%rax,8), %r10
    
    movsd (%r10), %xmm1
    andpd %xmm1, %xmm1     # absolute value (clear sign bit using AND with itself? No! Need mask)
    # Actually, use proper absolute value:
    movq $0x7fffffffffffffff, %rax
    movq %rax, %xmm2
    andpd %xmm2, %xmm1
    
    ucomisd %xmm1, %xmm0
    jae pivot_next
    movapd %xmm1, %xmm0
    movq %r8, %r9
pivot_next:
    incq %r8
    cmpq %r12, %r8
    jl pivot_loop

pivot_found:
    # Store ipiv[k]
    movq %r9, (%r14,%r15,8)

    # Check if pivot is zero
    movq %r12, %rax
    imulq %r9, %rax
    addq %r15, %rax
    leaq (%r13,%rax,8), %r10
    movsd (%r10), %xmm0
    xorps %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jne pivot_nonzero
    
    # Pivot is zero, set result if first
    cmpq $0, %rbx
    jne skip_set
    leaq 1(%r15), %rbx
skip_set:
    # Still need to handle swap (which is no-op since pivot_index == k when zero)
    # But we still need to do elimination correctly - just skip it since all values in column k are zero
    incq %r15
    jmp lu_outer

pivot_nonzero:
    # Perform row swap if needed
    cmpq %r15, %r9
    je no_swap
    
    # Swap rows k and pivot_index
    movq %r12, %rax
    imulq %r15, %rax       # rax = k*n
    movq %r12, %rcx
    imulq %r9, %rcx        # rcx = pivot*n
    
    # Row k address
    movq %r13, %rsi
    addq %rax, %rsi
    # Row pivot address
    movq %r13, %rdi
    addq %rcx, %rdi
    
    # Swap n doubles
    xorl %eax, %eax
swap_loop:
    cmpq %r12, %rax
    jge swap_done
    movsd (%rsi,%rax,8), %xmm0
    movsd (%rdi,%rax,8), %xmm1
    movsd %xmm1, (%rsi,%rax,8)
    movsd %xmm0, (%rdi,%rax,8)
    incq %rax
    jmp swap_loop
swap_done:

no_swap:
    # Now elimination: for i from k+1 to n-1:
    #   L[i][k] = A[i][k] / A[k][k]
    #   then update row i

    movq %r12, %rax
    imulq %r15, %rax
    addq %r15, %rax
    leaq (%r13,%rax,8), %r10
    movsd (%r10), %xmm0    # pivot = A[k][k]

    movq %r15, %r8
    incq %r8               # i = k+1
    cmpq %r12, %r8
    jge elimination_done

elim_i_loop:
    # Compute A[i*n+k]
    movq %r12, %rax
    imulq %r8, %rax
    addq %r15, %rax
    leaq (%r13,%rax,8), %r10
    
    movsd (%r10), %xmm1
    divsd %xmm0, %xmm1     # xmm1 = A[i][k] / pivot
    movsd %xmm1, (%r10)    # store L[i][k]

    # Update row i: for j=k+1 to n-1: A[i][j] -= L[i][k] * A[k][j]
    leaq 1(%r15), %rax     # j = k+1
    cmpq %r12, %rax
    jge next_i

    # Compute base offsets
    movq %r12, %rcx
    imulq %r15, %rcx       # rcx = k*n (row k offset)
    movq %r12, %rdx
    imulq %r8, %rdx        # rdx = i*n (row i offset)

update_j_loop:
    # A[i][j] = A[i][j] - L * A[k][j]
    leaq (%r13,%rdx,8), %r10   # row i base
    leaq (%r13,%rcx,8), %r11   # row k base
    
    movsd (%r10,%rax,8), %xmm2
    movsd (%r11,%rax,8), %xmm3
    mulsd %xmm1, %xmm3
    subsd %xmm3, %xmm2
    movsd %xmm2, (%r10,%rax,8)
    
    incq %rax
    cmpq %r12, %rax
    jl update_j_loop

next_i:
    incq %r8
    cmpq %r12, %r8
    jl elim_i_loop

elimination_done:
    incq %r15
    jmp lu_outer

lu_done:
    movq %rbx, %rax
    addq $24, %rsp        # remove saved arguments
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
