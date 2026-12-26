.globl lower_bound
lower_bound:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements in sorted array)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output indices array)
    
    xor %r9, %r9            # t = 0 (query index)
    
.query_loop:
    cmp %rdx, %r9           # if t >= q
    jge .done               # we're done
    
    mov (%rcx, %r9, 8), %r10    # r10 = keys[t]
    xor %r11, %r11              # left = 0
    mov %rdi, %r12              # right = n
    
.binary_search:
    cmp %r12, %r11          # while left < right
    jge .binary_search_done
    
    mov %r11, %r13
    add %r12, %r13
    shr $1, %r13            # mid = (left + right) >> 1
    
    cmp %r10, (%rsi, %r13, 8)   # compare sorted[mid] with keys[t]
    jl .update_left             # if sorted[mid] < keys[t]
    
    # sorted[mid] >= keys[t], search left half
    mov %r13, %r12          # right = mid
    jmp .binary_search
    
.update_left:
    # sorted[mid] < keys[t], search right half
    mov %r13, %r11
    inc %r11                # left = mid + 1
    jmp .binary_search
    
.binary_search_done:
    mov %r11, (%r8, %r9, 8)     # idx[t] = left
    inc %r9                     # t++
    jmp .query_loop
    
.done:
    ret
