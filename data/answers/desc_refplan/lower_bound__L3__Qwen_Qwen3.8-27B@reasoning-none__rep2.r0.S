    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8 = idx

    # Save q in r12 (callee-saved) to use as loop counter
    # Actually, we can just use rdx and be done since we only use caller-saved
    # But we need to be careful: rdx is q, we'll use it as counter
    
    # Let's use r12 for q (save it)
    mov r12, rdx
    xor rdx, rdx

outer_loop:
    test r12, r12
    jle end_outer

    # Load current key
    mov r10, [rcx]
    
    # Binary search: lo = 0, hi = n
    xor r11, r11          # lo = 0
    mov rax, rdi          # hi = n

inner_loop:
    # if lo >= hi, break
    cmp r11, rax
    jge inner_done

    # mid = (lo + hi) >> 1
    # Use LEA for (lo + hi), then SHR
    lea r9, [r11 + rax]   # r9 = lo + hi
    shr r9, 1             # r9 = mid

    # Compare sorted[mid] with key
    # sorted + 8*mid
    lea rax, [rsi + r9*8]  # rax = &sorted[mid]
    mov rax, [rax]         # rax = sorted[mid]
    cmp r10, rax           # compare key with sorted[mid]
    # if key > sorted[mid], then lo = mid + 1
    # if key <= sorted[mid], then hi = mid
    jg key_greater

    # key <= sorted[mid], so hi = mid
    mov rax, r9            # hi = mid
    jmp inner_loop

key_greater:
    # key > sorted[mid], so lo = mid + 1
    lea r11, [r9 + 1]     # lo = mid + 1
    jmp inner_loop

inner_done:
    # Store lo (r11) to idx
    mov [r8], r11

    # Advance pointers
    add rcx, 8
    add r8, 8
    dec r12
    jmp outer_loop

end_outer:
    ret

    .size lower_bound, .-lower_bound
