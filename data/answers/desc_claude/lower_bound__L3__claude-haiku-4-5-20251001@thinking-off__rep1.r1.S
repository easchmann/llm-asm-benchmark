.global lower_bound

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n
# rsi = sorted
# rdx = q
# rcx = keys
# r8 = idx

lower_bound:
    # Save callee-saved registers
    push %r12
    push %r13
    
    # Handle edge case: n <= 0
    cmp $0, %rdi
    jle .zero_result
    
    # Process each key
    xor %r9, %r9                # r9 = key index (0 to q-1)
    
.key_loop:
    cmp %r9, %rdx               # Check if we've processed all keys
    jle .done
    
    # Load current key
    mov (%rcx, %r9, 8), %r10    # r10 = keys[key_index]
    
    # Binary search for this key in sorted array
    xor %r11, %r11              # r11 = left = 0
    mov %rdi, %r12              # r12 = right = n
    
.binary_search_loop:
    cmp %r11, %r12              # if (left >= right) break
    jle .binary_search_done
    
    # mid = (left + right) / 2
    mov %r11, %rax
    add %r12, %rax
    shr $1, %rax                # rax = mid
    
    # Load sorted[mid]
    mov (%rsi, %rax, 8), %r13   # r13 = sorted[mid]
    
    # Compare key with sorted[mid]
    cmp %r10, %r13              # Compare sorted[mid] with key
    jl .search_right            # If sorted[mid] < key, search right half
    
    # sorted[mid] >= key, search left half (including mid)
    mov %rax, %r12              # right = mid
    jmp .binary_search_loop
    
.search_right:
    # sorted[mid] < key, search right half
    lea 1(%rax), %r11           # left = mid + 1
    jmp .binary_search_loop
    
.binary_search_done:
    # r11 now contains the lower bound index for this key
    mov %r11, (%r8, %r9, 8)     # idx[key_index] = left
    
    inc %r9                      # Move to next key
    jmp .key_loop
    
.zero_result:
    # If n <= 0, all indices should be 0
    xor %r9, %r9
.zero_loop:
    cmp %r9, %rdx
    jle .done
    mov $0, (%r8, %r9, 8)
    inc %r9
    jmp .zero_loop
    
.done:
    # Restore callee-saved registers
    pop %r13
    pop %r12
    ret
