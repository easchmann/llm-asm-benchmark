.globl lower_bound
lower_bound:
    # rdi = n (number of elements in sorted)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of keys)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    push rbx
    
    test rdx, rdx           # if q == 0, return
    jz .L_done
    
    xor r9, r9              # r9 = i (key index)
    
.L_key_loop:
    cmp r9, rdx             # if i >= q, return
    jle .L_done
    
    mov rax, [rcx + r9*8]   # rax = keys[i] (current key)
    
    xor r10, r10            # r10 = left = 0
    mov r11, rdi            # r11 = right = n
    
.L_binary_search:
    cmp r10, r11            # while left < right
    jle .L_search_done
    
    # Calculate mid = (left + right) / 2
    mov rbx, r10
    add rbx, r11
    shr rbx, 1              # rbx = mid
    
    # Compare key with sorted[mid]
    cmp rax, [rsi + rbx*8]  # compare key (rax) with sorted[mid]
    jge .L_right_half       # if sorted[mid] >= key, search right half
    
    # sorted[mid] < key, so left = mid + 1
    lea r10, [rbx + 1]
    jmp .L_binary_search
    
.L_right_half:
    # sorted[mid] >= key, so right = mid
    mov r11, rbx
    jmp .L_binary_search
    
.L_search_done:
    # r10 contains the lower_bound index
    mov [r8 + r9*8], r10    # idx[i] = r10
    
    inc r9                  # i++
    jmp .L_key_loop
    
.L_done:
    pop rbx
    ret
