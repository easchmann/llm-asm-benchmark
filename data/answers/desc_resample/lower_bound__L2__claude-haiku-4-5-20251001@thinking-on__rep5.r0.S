.globl lower_bound
lower_bound:
    # Function arguments (System V AMD64 ABI):
    # rdi = n (number of elements in sorted)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of keys)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    # Preserve callee-saved register r13
    push r13
    
    xor r9, r9              # t = 0 (outer loop counter)
    
.L_key_loop:
    cmp r9, rdx             # if t >= q
    jge .L_done             # we're finished
    
    mov r10, [rcx + r9*8]   # r10 = keys[t]
    
    # Binary search: find min i where i == n or sorted[i] >= keys[t]
    xor r11, r11            # left = 0
    mov rax, rdi            # right = n
    
.L_bsearch:
    cmp r11, rax            # while left < right
    jge .L_bsearch_done
    
    mov r13, r11
    add r13, rax            # r13 = left + right
    shr r13, 1              # mid = (left + right) >> 1
    
    cmp qword [rsi + r13*8], r10    # compare sorted[mid] with keys[t]
    jl .L_move_left         # if sorted[mid] < keys[t], go right
    
    # sorted[mid] >= keys[t], try searching left
    mov rax, r13            # right = mid
    jmp .L_bsearch
    
.L_move_left:
    lea r11, [r13 + 1]      # left = mid + 1
    jmp .L_bsearch
    
.L_bsearch_done:
    mov [r8 + r9*8], r11    # idx[t] = left (the lower bound)
    inc r9                  # t++
    jmp .L_key_loop
    
.L_done:
    pop r13                 # restore r13
    ret
