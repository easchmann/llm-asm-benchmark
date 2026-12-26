.globl lower_bound

.text
lower_bound:
    # rdi = n (number of elements in sorted)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries/keys)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    # Handle edge case: q == 0
    test rdx, rdx
    jz .Ldone
    
    # Initialize loop counter for queries
    xor r9, r9  # r9 = t (current query index)
    
.Louter_loop:
    # Process query t
    # Initialize binary search bounds
    xor r10, r10    # r10 = lo = 0
    mov r11, rdi    # r11 = hi = n
    
    # Load current key
    mov r12, [rcx + r9*8]  # r12 = keys[t]
    
.Linner_loop:
    # Check while (lo < hi)
    cmp r10, r11
    jge .Linner_done
    
    # Calculate mid = lo + (hi - lo) / 2
    mov r13, r11
    sub r13, r10        # r13 = hi - lo
    shr r13, 1          # r13 = (hi - lo) / 2
    add r13, r10        # r13 = mid
    
    # Load sorted[mid]
    mov r14, [rsi + r13*8]  # r14 = sorted[mid]
    
    # Compare: if (sorted[mid] < keys[t])
    cmp r14, r12
    jge .Lelse_branch
    
    # True branch: lo = mid + 1
    lea r10, [r13 + 1]  # r10 = mid + 1
    jmp .Linner_loop
    
.Lelse_branch:
    # False branch: hi = mid
    mov r11, r13        # r11 = mid
    jmp .Linner_loop
    
.Linner_done:
    # Store result: idx[t] = lo
    mov [r8 + r9*8], r10
    
    # Move to next query
    inc r9
    cmp r9, rdx
    jl .Louter_loop
    
.Ldone:
    ret
