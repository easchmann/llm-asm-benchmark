.text
.globl lower_bound

lower_bound:
    push r12
    push r13
    
    test rdx, rdx
    jz .Ldone
    
    xor r9, r9              # query_idx = 0
    
.Lquery_loop:
    xor r10, r10            # left = 0
    mov r11, rdi            # right = n
    mov r12, [rcx + r9*8]   # key = keys[query_idx]
    
.Lbinary_search:
    cmp r10, r11
    jge .Lbinary_search_done
    
    # Calculate mid = (left + right) / 2
    mov rax, r10
    add rax, r11
    shr rax, 1
    
    # Load sorted[mid]
    mov r13, [rsi + rax*8]
    
    # Compare sorted[mid] with key
    cmp r13, r12
    jl .Lgo_right
    
    # sorted[mid] >= key, search left (including mid)
    mov r11, rax            # right = mid
    jmp .Lbinary_search
    
.Lgo_right:
    # sorted[mid] < key, search right
    lea r10, [rax + 1]      # left = mid + 1
    jmp .Lbinary_search
    
.Lbinary_search_done:
    # Store result
    mov [r8 + r9*8], r10    # idx[query_idx] = left
    
    # Next query
    inc r9
    cmp r9, rdx
    jl .Lquery_loop
    
.Ldone:
    pop r13
    pop r12
    ret
