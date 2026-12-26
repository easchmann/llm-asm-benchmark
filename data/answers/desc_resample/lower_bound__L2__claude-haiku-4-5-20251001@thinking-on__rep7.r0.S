.globl lower_bound
lower_bound:
    # rdi = n (number of sorted elements)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    # Save callee-saved registers
    push %r12
    push %r13
    
    # Check if q == 0
    cmp $0, %rdx
    je .restore_and_done
    
    xor %r9, %r9        # t = 0 (query index)
    
.query_loop:
    cmp %r9, %rdx       # if t >= q, done
    jge .restore_and_done
    
    mov (%rcx, %r9, 8), %r10    # key = keys[t]
    
    # Binary search for lower_bound of key in sorted array
    xor %r11, %r11      # left = 0
    mov %rdi, %r12      # right = n
    
.binary_search:
    cmp %r11, %r12      # if left >= right, done
    jge .binary_search_done
    
    # mid = (left + right) / 2
    mov %r11, %rax
    add %r12, %rax
    shr $1, %rax
    
    # Compare key with sorted[mid]
    mov (%rsi, %rax, 8), %r13
    cmp %r10, %r13      # compare sorted[mid] with key
    jl .sorted_mid_lt_key
    
    # sorted[mid] >= key, search left half (including mid)
    mov %rax, %r12      # right = mid
    jmp .binary_search
    
.sorted_mid_lt_key:
    # sorted[mid] < key, search right half (excluding mid)
    lea 1(%rax), %r11   # left = mid + 1
    jmp .binary_search
    
.binary_search_done:
    # idx[t] = left (the answer)
    mov %r11, (%r8, %r9, 8)
    
    # Process next query
    inc %r9
    jmp .query_loop
    
.restore_and_done:
    # Restore callee-saved registers
    pop %r13
    pop %r12
    ret
