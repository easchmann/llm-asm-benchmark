.globl lower_bound
.type lower_bound, @function
lower_bound:
    # rdi = n (number of elements in sorted array)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of keys)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output indices)
    
    # Save callee-saved registers
    pushq %r12
    pushq %r13
    
    xorq %r9, %r9           # r9 = t (current key index)
    
.outer_loop:
    cmpq %rdx, %r9          # if t >= q, we're done
    jge .done
    
    # Load keys[t] into r10
    movq (%rcx, %r9, 8), %r10
    
    # Initialize binary search bounds
    xorq %r11, %r11         # left = 0
    movq %rdi, %r12         # right = n
    
.binary_search_loop:
    cmpq %r12, %r11         # if left >= right, exit binary search
    jge .binary_search_done
    
    # Compute mid = (left + right) / 2
    movq %r11, %rax
    addq %r12, %rax
    shrq $1, %rax           # rax = mid
    
    # Load sorted[mid]
    movq (%rsi, %rax, 8), %r13
    
    # Compare sorted[mid] with keys[t]
    cmpq %r10, %r13
    jge .else_branch        # if sorted[mid] >= keys[t], branch
    
    # sorted[mid] < keys[t], so left = mid + 1
    movq %rax, %r11
    incq %r11
    jmp .binary_search_loop
    
.else_branch:
    # sorted[mid] >= keys[t], so right = mid
    movq %rax, %r12
    jmp .binary_search_loop
    
.binary_search_done:
    # At this point, r11 contains the lower bound index
    # Store idx[t] = left
    movq %r11, (%r8, %r9, 8)
    
    # Move to next key
    incq %r9
    jmp .outer_loop
    
.done:
    # Restore callee-saved registers
    popq %r13
    popq %r12
    ret
