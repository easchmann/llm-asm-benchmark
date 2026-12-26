.text
.globl lower_bound
lower_bound:
    # rdi = n (number of elements in sorted)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to result array)
    
    xor %r9, %r9                # r9 = query index
    
.query_loop:
    cmp %rdx, %r9
    jge .done
    
    mov (%rcx, %r9, 8), %rax    # rax = keys[r9]
    
    # Binary search: left in r10, right in r11
    xor %r10, %r10              # left = 0
    mov %rdi, %r11              # right = n
    
.search_loop:
    cmp %r11, %r10
    jge .search_end
    
    # mid = (left + right) / 2
    mov %r10, %r12
    add %r11, %r12
    shr $1, %r12
    
    # Compare sorted[mid] with key (rax)
    cmpq %rax, (%rsi, %r12, 8)
    jl .search_right
    
    # sorted[mid] >= key, search left half
    mov %r12, %r11              # right = mid
    jmp .search_loop
    
.search_right:
    # sorted[mid] < key, search right half
    mov %r12, %r10
    add $1, %r10                # left = mid + 1
    jmp .search_loop
    
.search_end:
    # Store result
    mov %r10, (%r8, %r9, 8)     # idx[r9] = left
    
    # Next query
    inc %r9
    jmp .query_loop
    
.done:
    ret
