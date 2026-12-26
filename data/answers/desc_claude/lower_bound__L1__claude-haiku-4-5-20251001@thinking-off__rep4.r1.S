.globl lower_bound
.type lower_bound, @function

lower_bound:
    # Arguments:
    # rdi = n (number of elements in sorted array)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    
    # Handle edge cases
    test %rdi, %rdi
    jz .done
    test %rdx, %rdx
    jz .done
    
    # r12 = n
    # r13 = q
    mov %rdi, %r12
    mov %rdx, %r13
    
    xor %r9, %r9        # r9 = query index (t)
    
.query_loop:
    cmp %r9, %r13
    jle .done
    
    # Get current key
    mov (%rcx, %r9, 8), %rax    # rax = keys[t]
    
    # Binary search in sorted array
    xor %r10, %r10              # r10 = left = 0
    mov %r12, %r11              # r11 = right = n
    
.binary_search:
    cmp %r10, %r11
    jle .search_done
    
    # Calculate mid = (left + right) / 2
    mov %r10, %rbx
    add %r11, %rbx
    shr $1, %rbx                # rbx = mid
    
    # Load sorted[mid]
    mov (%rsi, %rbx, 8), %r14   # r14 = sorted[mid]
    
    # Compare sorted[mid] with keys[t]
    cmp %rax, %r14
    jge .mid_ge_key             # if sorted[mid] >= keys[t], search left
    
    # sorted[mid] < keys[t], search right
    lea 1(%rbx), %r10           # left = mid + 1
    jmp .binary_search
    
.mid_ge_key:
    # sorted[mid] >= keys[t], search left (including mid)
    mov %rbx, %r11              # right = mid
    jmp .binary_search
    
.search_done:
    # r10 now contains the answer for this query
    mov %r10, (%r8, %r9, 8)     # idx[t] = r10
    
    inc %r9
    jmp .query_loop
    
.done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
