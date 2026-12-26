.globl lower_bound

.text
lower_bound:
    # rdi = n (number of elements in sorted)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries/keys)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    # Handle edge case: q == 0
    testq %rdx, %rdx
    jz .Ldone
    
    # Initialize loop counter for queries
    xorq %r9, %r9  # r9 = t (current query index)
    
.Louter_loop:
    # Process query t
    # Initialize binary search bounds
    xorq %r10, %r10    # r10 = lo = 0
    movq %rdi, %r11    # r11 = hi = n
    
    # Load current key
    movq (%rcx,%r9,8), %rax  # rax = keys[t]
    
.Linner_loop:
    # Check while (lo < hi)
    cmpq %r11, %r10
    jge .Linner_done
    
    # Calculate mid = lo + (hi - lo) / 2
    movq %r11, %r2     # r2 = hi
    subq %r10, %r2     # r2 = hi - lo
    shrq $1, %r2       # r2 = (hi - lo) / 2
    addq %r10, %r2     # r2 = mid
    
    # Load sorted[mid]
    movq (%rsi,%r2,8), %r3  # r3 = sorted[mid]
    
    # Compare: if (sorted[mid] < keys[t])
    cmpq %rax, %r3
    jge .Lelse_branch
    
    # True branch: lo = mid + 1
    leaq 1(%r2), %r10  # r10 = mid + 1
    jmp .Linner_loop
    
.Lelse_branch:
    # False branch: hi = mid
    movq %r2, %r11     # r11 = mid
    jmp .Linner_loop
    
.Linner_done:
    # Store result: idx[t] = lo
    movq %r10, (%r8,%r9,8)
    
    # Move to next query
    incq %r9
    cmpq %rdx, %r9
    jl .Louter_loop
    
.Ldone:
    ret
