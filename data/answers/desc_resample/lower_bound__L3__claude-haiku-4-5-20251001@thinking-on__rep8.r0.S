.text
.globl lower_bound

lower_bound:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (size of sorted array)
    # rsi = sorted (pointer to sorted array of longs)
    # rdx = q (number of keys)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    # Check if q == 0
    testq %rdx, %rdx
    jz .done
    
    # Initialize key counter
    xorq %r9, %r9
    
.key_loop:
    # Check if we've processed all keys
    cmpq %rdx, %r9
    jge .done
    
    # Load current key
    movq (%rcx,%r9,8), %r10
    
    # Initialize binary search: left = 0, right = n
    xorq %r11, %r11
    movq %rdi, %rax
    
.binary_loop:
    # Check loop condition: left < right
    cmpq %rax, %r11
    jge .binary_done
    
    # Calculate mid = (left + right) / 2
    movq %r11, %rcx
    addq %rax, %rcx
    shrq $1, %rcx
    
    # Compare sorted[mid] with key
    # cmpq computes: sorted[mid] - key
    cmpq %r10, (%rsi,%rcx,8)
    jge .update_right
    
    # If sorted[mid] < key, then left = mid + 1
    leaq 1(%rcx), %r11
    jmp .binary_loop
    
.update_right:
    # If sorted[mid] >= key, then right = mid
    movq %rcx, %rax
    jmp .binary_loop
    
.binary_done:
    # Store result: idx[key_counter] = left
    movq %r11, (%r8,%r9,8)
    
    # Increment key counter and continue
    incq %r9
    jmp .key_loop
    
.done:
    ret
