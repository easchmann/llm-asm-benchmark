.globl lower_bound
lower_bound:
    # rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
    xor r9, r9  # query index
    
loop_queries:
    cmp r9, rdx
    jge done
    
    mov rax, [rcx + r9*8]  # keys[t]
    xor r10, r10           # left = 0
    mov r11, rdi           # right = n
    
binary_search:
    cmp r10, r11
    jge binary_search_done
    
    mov r12, r10
    add r12, r11
    shr r12, 1             # mid = (left + right) / 2
    
    mov r13, [rsi + r12*8]  # sorted[mid]
    cmp r13, rax            # compare with keys[t]
    jge mid_ge_key
    
    # sorted[mid] < keys[t], search right
    lea r10, [r12 + 1]  # left = mid + 1
    jmp binary_search
    
mid_ge_key:
    # sorted[mid] >= keys[t], search left
    mov r11, r12  # right = mid
    jmp binary_search
    
binary_search_done:
    mov [r8 + r9*8], r10  # idx[t] = left
    inc r9
    jmp loop_queries
    
done:
    ret
