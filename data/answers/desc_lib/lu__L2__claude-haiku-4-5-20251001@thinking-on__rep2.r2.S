.globl lu
lu:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = A (pointer to matrix)
    movq %rdx, %r14          # r14 = ipiv (pointer to pivot indices)
    xorq %r15, %r15          # r15 = return value (0 or k+1)
    
    # Mask for absolute value: 0x7fffffffffffffff (clears sign bit)
    movq $0x7fffffffffffffff, %r10
    movq %r10, %xmm7         # xmm7 = mask
    
    xorq %r8, %r8            # r8 = k (outer loop counter, starts at 0)
    
.Louter_loop:
    cmpq %r12, %r8           # Compare k with n
    jge .Ldone               # If k >= n, exit loop
    
    # Find pivot: search for max |A[i,k]| where i >= k
    movq %r8, %r9            # r9 = pivot_row = k
    
    # Get initial max value |A[k,k]|
    movq %r8, %rax           # rax = k
    imulq %r12, %rax         # rax = k * n
    addq %r8, %rax           # rax = k * n + k (element index)
    movsd (%r13,%rax,8), %xmm0  # xmm0 = A[k,k]
    pand %xmm7, %xmm0        # xmm0 = |A[k,k]| (bitwise AND with mask)
    movapd %xmm0, %xmm1      # xmm1 = max absolute value
    
    # Search rows k+1 to n-1
    movq %r8, %r10           # r10 = i = k
    addq $1, %r10            # r10 = k + 1
    
.Lpivot_search:
    cmpq %r12, %r10          # Compare i with n
    jge .Lpivot_found        # If i >= n, pivot search complete
    
    movq %r10, %rax          # rax = i
    imulq %r12, %rax         # rax = i * n
    addq %r8, %rax           # rax = i * n + k (element index)
    movsd (%r13,%rax,8), %xmm0  # xmm0 = A[i,k]
    pand %xmm7, %xmm0        # xmm0 = |A[i,k]|
    comisd %xmm1, %xmm0      # Compare xmm0 with xmm1 (|A[i,k]| with max)
    jbe .Lpivot_skip         # If |A[i,k]| <= max, skip update
    movapd %xmm0, %xmm1      # Update max value
    movq %r10, %r9           # Update pivot row
    
.Lpivot_skip:
    addq $1, %r10            # Increment i
    jmp .Lpivot_search
    
.Lpivot_found:
    movq %r9, (%r14,%r8,8)   # ipiv[k] = pivot_row
    
    # Check if pivot is zero
    xorpd %xmm0, %xmm0       # xmm0 = 0.0
    comisd %xmm1, %xmm0      # Compare 0.0 with max absolute value
    je .Lpivot_is_zero       # If equal (pivot is zero), jump to handle zero case
    
    # Non-zero pivot: swap rows k and pivot_row if needed
    cmpq %r9, %r8            # Compare k with pivot_row
    je .Lno_swap             # If equal, no swap needed
    
    # Swap rows k and pivot_row
    movq %r8, %r10           # r10 = j (column counter, starts at k)
.Lswap_loop:
    cmpq %r12, %r10          # Compare j with n
    jge .Lno_swap            # If j >= n, swap complete
    
    movq %r8, %rax           # rax = k
    imulq %r12, %rax         # rax = k * n
    addq %r10, %rax          # rax = k * n + j
    movq %r9, %rcx           # rcx = pivot_row
    imulq %r12, %rcx         # rcx = pivot_row * n
    addq %r10, %rcx          # rcx = pivot_row * n + j
    
    movsd (%r13,%rax,8), %xmm0   # xmm0 = A[k,j]
    movsd (%r13,%rcx,8), %xmm1   # xmm1 = A[pivot_row,j]
    movsd %xmm0, (%r13,%rcx,8)   # A[pivot_row,j] = A[k,j]
    movsd %xmm1, (%r13,%rax,8)   # A[k,j] = A[pivot_row,j]
    
    addq $1, %r10            # Increment j
    jmp .Lswap_loop
    
.Lno_swap:
    # Get pivot element A[k,k]
    movq %r8, %rax           # rax = k
    imulq %r12, %rax         # rax = k * n
    addq %r8, %rax           # rax = k * n + k
    movsd (%r13,%rax,8), %xmm3   # xmm3 = A[k,k] (pivot element)
    
    # Divide column k (rows k+1 to n-1) by pivot
    movq %r8, %r10           # r10 = i (row counter)
    addq $1, %r10            # r10 = k + 1
    
.Ldivide_loop:
    cmpq %r12, %r10          # Compare i with n
    jge .Lupdate_section     # If i >= n, division complete
    
    movq %r10, %rax          # rax = i
    imulq %r12, %rax         # rax = i * n
    addq %r8, %rax           # rax = i * n + k
    movsd (%r13,%rax,8), %xmm0   # xmm0 = A[i,k]
    divsd %xmm3, %xmm0       # xmm0 = A[i,k] / A[k,k]
    movsd %xmm0, (%r13,%rax,8)   # A[i,k] = xmm0
    
    addq $1, %r10            # Increment i
    jmp .Ldivide_loop
    
.Lpivot_is_zero:
    # Zero pivot: save return value and skip to next iteration (no update)
    cmpq $0, %r15            # Check if return value is already set
    jne .Louter_next         # If already set, skip to next iteration
    movq %r8, %r15           # r15 = k
    addq $1, %r15            # r15 = k + 1
    jmp .Louter_next         # Skip update section
    
.Lupdate_section:
    # Update A[i,j] -= A[i,k] * A[k,j] for i,j > k
    movq %r8, %r10           # r10 = j (column counter)
    addq $1, %r10            # r10 = k + 1
    
.Lupdate_col_loop:
    cmpq %r12, %r10          # Compare j with n
    jge .Louter_next         # If j >= n, outer loop iteration complete
    
    movq %r8, %r11           # r11 = i (row counter)
    addq $1, %r11            # r11 = k + 1
    
.Lupdate_row_loop:
    cmpq %r12, %r11          # Compare i with n
    jge .Lupdate_col_next    # If i >= n, move to next column
    
    movq %r11, %rax          # rax = i
    imulq %r12, %rax         # rax = i * n
    addq %r10, %rax          # rax = i * n + j
    movsd (%r13,%rax,8), %xmm0   # xmm0 = A[i,j]
    
    movq %r11, %rbx          # rbx = i
    imulq %r12, %rbx         # rbx = i * n
    addq %r8, %rbx           # rbx = i * n + k
    movsd (%r13,%rbx,8), %xmm1   # xmm1 = A[i,k]
    
    movq %r8, %rcx           # rcx = k
    imulq %r12, %rcx         # rcx = k * n
    addq %r10, %rcx          # rcx = k * n + j
    movsd (%r13,%rcx,8), %xmm2   # xmm2 = A[k,j]
    
    mulsd %xmm2, %xmm1       # xmm1 = A[i,k] * A[k,j]
    subsd %xmm1, %xmm0       # xmm0 = A[i,j] - A[i,k] * A[k,j]
    movsd %xmm0, (%r13,%rax,8)   # A[i,j] = xmm0
    
    addq $1, %r11            # Increment i
    jmp .Lupdate_row_loop
    
.Lupdate_col_next:
    addq $1, %r10            # Increment j
    jmp .Lupdate_col_loop
    
.Louter_next:
    addq $1, %r8             # Increment k
    jmp .Louter_loop
    
.Ldone:
    movq %r15, %rax          # Return value in rax
    
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
