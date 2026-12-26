.globl lower_bound

lower_bound:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements in sorted)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    # We'll implement binary search for each query
    
    test rdx, rdx           # if q == 0, we're done
    jz .done
    
    xor r9, r9              # r9 = current query index (t)
    
.query_loop:
    cmp r9, rdx             # if t >= q, we're done
    jge .done
    
    # For this query, we need to find lower_bound
    # keys[t] is at rcx + r9*8
    mov rax, [rcx + r9*8]   # rax = keys[t]
    
    # Binary search: left = 0, right = n
    xor r10, r10            # r10 = left
    mov r11, rdi            # r11 = right
    
.binary_search:
    cmp r10, r11            # if left >= right, we found it
    jge .found_idx
    
    # mid = (left + right) / 2
    mov r12, r10
    add r12, r11
    shr r12, 1              # r12 = mid
    
    # Compare sorted[mid] with keys[t]
    mov r13, [rsi + r12*8]  # r13 = sorted[mid]
    
    cmp r13, rax            # compare sorted[mid] with keys[t]
    jl .search_right        # if sorted[mid] < keys[t], search right
    
    # sorted[mid] >= keys[t], so answer might be mid or left
    mov r11, r12            # right = mid
    jmp .binary_search
    
.search_right:
    # sorted[mid] < keys[t], so answer is to the right
    lea r10, [r12 + 1]      # left = mid + 1
    jmp .binary_search
    
.found_idx:
    # r10 now contains the answer (the smallest i where sorted[i] >= keys[t])
    mov [r8 + r9*8], r10    # idx[t] = r10
    
    inc r9                  # t++
    jmp .query_loop
    
.done:
    ret
