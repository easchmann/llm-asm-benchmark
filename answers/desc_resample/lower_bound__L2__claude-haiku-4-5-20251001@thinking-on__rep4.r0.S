.globl lower_bound
lower_bound:
    # Parameters (System V x86-64 calling convention):
    # rdi = n (number of sorted elements)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output indices)
    
    xor %r9, %r9                # r9 = query index = 0
    
.loop_queries:
    cmp %r9, %rdx               # if query_index >= q
    jge .done
    
    # Get the current key
    mov (%rcx, %r9, 8), %r10    # r10 = keys[query_index]
    
    # Binary search for lower_bound of this key
    xor %r11, %r11              # r11 = left = 0
    mov %rdi, %r12              # r12 = right = n
    
.binary_search:
    cmp %r11, %r12              # if left >= right
    jge .search_done            # exit binary search
    
    # Compute mid = (left + right) / 2
    lea (%r11, %r12), %rax
    shr $1, %rax                # rax = mid
    
    # Get sorted[mid] and compare with key
    mov (%rsi, %rax, 8), %r13   # r13 = sorted[mid]
    cmp %r13, %r10              # if sorted[mid] < key
    jl .search_right
    
    # sorted[mid] >= key, search left half
    mov %rax, %r12              # right = mid
    jmp .binary_search
    
.search_right:
    # sorted[mid] < key, search right half
    lea 1(%rax), %r11           # left = mid + 1
    jmp .binary_search
    
.search_done:
    # r11 contains the lower_bound index for this query
    mov %r11, (%r8, %r9, 8)    # idx[query_index] = r11
    
    # Move to next query
    inc %r9                     # query_index++
    jmp .loop_queries
    
.done:
    ret
