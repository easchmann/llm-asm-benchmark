.globl lower_bound

.text
lower_bound:
    # Arguments:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    # 
    # Registers:
    # r9 = key index
    # r10 = current key
    # r11 = left bound for binary search
    # r12 = right bound for binary search
    # r13 = mid point for binary search
    # r14 = sorted[mid]
    
    xorq %r9, %r9                 # key_index = 0
    
.key_loop:
    cmpq %rdx, %r9                # while (key_index < q)
    jge .done
    
    movq (%rcx, %r9, 8), %r10     # load keys[key_index]
    
    # Binary search setup
    xorq %r11, %r11               # left = 0
    movq %rdi, %r12               # right = n
    
.binary_search:
    cmpq %r12, %r11               # while (left < right)
    jge .search_done
    
    # Calculate mid = (left + right) / 2
    movq %r11, %r13
    addq %r12, %r13
    shrq $1, %r13
    
    # Load sorted[mid] and compare with key
    movq (%rsi, %r13, 8), %r14
    cmpq %r10, %r14               # if (sorted[mid] >= key)
    jge .update_right
    
    # sorted[mid] < key: search right half
    leaq 1(%r13), %r11
    jmp .binary_search
    
.update_right:
    # sorted[mid] >= key: search left half
    movq %r13, %r12
    jmp .binary_search
    
.search_done:
    # Store lower_bound index
    movq %r11, (%r8, %r9, 8)
    
    # Move to next key
    incq %r9
    jmp .key_loop
    
.done:
    ret
