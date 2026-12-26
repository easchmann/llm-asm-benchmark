.globl lower_bound
.text
.align 16
lower_bound:
    # Arguments:
    # rdi = n (size of sorted array)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output indices)
    
    pushq %r12          # Save callee-saved register
    
    xorq %r9, %r9       # t = 0 (query loop counter)
    
.loop_q:
    cmpq %rdx, %r9      # if t >= q, done
    jge .done
    
    # Load keys[t]
    movq (%rcx,%r9,8), %r10
    
    # Binary search: find minimum i in [0, n] where sorted[i] >= keys[t]
    xorq %r11, %r11     # left = 0
    movq %rdi, %r12     # right = n
    
.binary_search:
    cmpq %r12, %r11     # if left >= right, we're done
    jge .found
    
    # mid = (left + right) / 2
    movq %r11, %r13
    addq %r12, %r13
    shrq $1, %r13
    
    # Load sorted[mid]
    movq (%rsi,%r13,8), %rax
    
    # Compare sorted[mid] with key
    cmpq %r10, %rax     # Compare rax - r10
    jge .go_right       # If sorted[mid] >= key, search left half (including mid)
    
    # sorted[mid] < key, so we need to search right half
    leaq 1(%r13), %r11  # left = mid + 1
    jmp .binary_search
    
.go_right:
    # sorted[mid] >= key, so the answer is at or before mid
    movq %r13, %r12     # right = mid
    jmp .binary_search
    
.found:
    # r11 now contains the lower bound index
    movq %r11, (%r8,%r9,8)
    
    # Process next key
    incq %r9
    jmp .loop_q
    
.done:
    popq %r12
    ret
