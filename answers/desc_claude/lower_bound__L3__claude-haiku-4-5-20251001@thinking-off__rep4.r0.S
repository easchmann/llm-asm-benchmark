.globl lower_bound

lower_bound:
    # Arguments (System V AMD64 ABI):
    # rdi = n (number of elements in sorted)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of keys)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    # For each key in keys, we need to find the lower_bound in sorted
    # and store the result in idx
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save arguments
    mov r12, rdi        # r12 = n
    mov r13, rsi        # r13 = sorted
    mov r14, rdx        # r14 = q
    mov r15, rcx        # r15 = keys
    # r8 already has idx
    
    xor rbx, rbx        # rbx = current key index
    
.loop_keys:
    cmp rbx, r14
    jge .done
    
    # Load current key
    mov rax, [r15 + rbx*8]  # rax = keys[rbx]
    
    # Binary search in sorted array
    # left = 0, right = n
    xor r9, r9          # r9 = left = 0
    mov r10, r12        # r10 = right = n
    
.binary_search:
    cmp r9, r10
    jge .bs_done
    
    # mid = (left + right) / 2
    mov r11, r9
    add r11, r10
    shr r11, 1          # r11 = mid
    
    # Load sorted[mid]
    mov rcx, [r13 + r11*8]  # rcx = sorted[mid]
    
    # Compare sorted[mid] with key (rax)
    cmp rcx, rax
    jl .bs_move_left    # if sorted[mid] < key, move left pointer
    
    # sorted[mid] >= key, so we move right pointer
    mov r10, r11        # right = mid
    jmp .binary_search
    
.bs_move_left:
    # sorted[mid] < key, so we move left pointer
    lea r9, [r11 + 1]   # left = mid + 1
    jmp .binary_search
    
.bs_done:
    # r9 now contains the lower_bound position
    mov [r8 + rbx*8], r9    # idx[rbx] = r9
    
    inc rbx
    jmp .loop_keys
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
