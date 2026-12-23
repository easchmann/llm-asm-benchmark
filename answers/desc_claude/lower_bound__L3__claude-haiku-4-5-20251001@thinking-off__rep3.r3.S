.globl lower_bound

lower_bound:
    # rdi = n (number of elements in sorted)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of keys)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output idx array)
    
    # Save callee-saved registers
    pushq %r12
    pushq %r13
    
    cmpq $0, %rdx           # if q <= 0, return
    jle .done
    
    cmpq $0, %rdi           # if n <= 0, return
    jle .done
    
    xorq %r9, %r9           # r9 = loop counter for keys (i = 0)
    
.key_loop:
    cmpq %rdx, %r9          # while i < q
    jge .done
    
    movq (%rcx, %r9, 8), %r10  # r10 = keys[i]
    
    # Binary search for lower_bound of keys[i] in sorted array
    xorq %r11, %r11         # left = 0
    movq %rdi, %r12         # right = n
    
.binary_search:
    cmpq %r12, %r11         # while left < right
    jge .search_done
    
    movq %r11, %r13
    addq %r12, %r13
    sarq $1, %r13           # mid = (left + right) >> 1
    
    movq (%rsi, %r13, 8), %rax # rax = sorted[mid]
    
    cmpq %r10, %rax         # if sorted[mid] < keys[i]
    jge .update_right
    
    leaq 1(%r13), %r11      # left = mid + 1
    jmp .binary_search
    
.update_right:
    movq %r13, %r12         # right = mid
    jmp .binary_search
    
.search_done:
    movq %r11, (%r8, %r9, 8)   # idx[i] = left
    
    incq %r9                # i++
    jmp .key_loop
    
.done:
    # Restore callee-saved registers
    popq %r13
    popq %r12
    ret
