.globl lower_bound
.text
lower_bound:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements in sorted)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of keys)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    # We need to process q queries, performing binary search for each
    # t goes from 0 to q-1
    
    xor r9, r9              # t = 0 (query counter)
    
.loop_queries:
    cmp r9, rdx             # while t < q
    jge .done
    
    # Binary search for keys[t]
    xor r10, r10            # lo = 0
    mov r11, rdi            # hi = n
    mov rax, [rcx + r9*8]   # rax = keys[t]
    
.binary_search_loop:
    cmp r10, r11            # while lo < hi
    jge .binary_search_done
    
    # mid = lo + (hi - lo) / 2
    mov r12, r11
    sub r12, r10            # r12 = hi - lo
    shr r12, 1              # r12 = (hi - lo) / 2
    add r12, r10            # r12 = mid = lo + (hi - lo) / 2
    
    # Load sorted[mid]
    mov r13, [rsi + r12*8]  # r13 = sorted[mid]
    
    # if (sorted[mid] < keys[t])
    cmp r13, rax            # compare sorted[mid] with keys[t]
    jge .else_branch        # if not less, go to else
    
    # lo = mid + 1
    mov r10, r12
    inc r10
    jmp .binary_search_loop
    
.else_branch:
    # hi = mid
    mov r11, r12
    jmp .binary_search_loop
    
.binary_search_done:
    # idx[t] = lo
    mov [r8 + r9*8], r10
    
    inc r9                  # t++
    jmp .loop_queries
    
.done:
    ret
