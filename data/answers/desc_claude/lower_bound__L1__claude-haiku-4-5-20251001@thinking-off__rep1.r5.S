.globl lower_bound

lower_bound:
    # Arguments:
    # rdi = n (size of sorted array)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    test %rdx, %rdx
    jz .done
    
    xor %r9, %r9            # r9 = query index (t)
    
.query_loop:
    cmp %rdx, %r9
    jge .done
    
    movq (%rcx, %r9, 8), %rax  # rax = keys[t]
    xor %r10, %r10          # r10 = left
    mov %rdi, %r11          # r11 = right (= n)
    
.binary_search:
    cmp %r11, %r10
    jge .found_idx
    
    # Calculate mid in r2 (caller-saved)
    mov %r10, %r2           # r2 = left
    add %r11, %r2           # r2 = left + right
    shr $1, %r2             # r2 = mid
    
    # Load sorted[mid] into r3
    movq (%rsi, %r2, 8), %r3  # r3 = sorted[mid]
    
    # Compare sorted[mid] with keys[t] (in rax)
    cmp %rax, %r3
    jl .search_right
    
    # sorted[mid] >= keys[t], search left
    mov %r2, %r11           # right = mid
    jmp .binary_search
    
.search_right:
    # sorted[mid] < keys[t], search right
    lea 1(%r2), %r10        # left = mid + 1
    jmp .binary_search
    
.found_idx:
    # r10 contains the answer
    movq %r10, (%r8, %r9, 8)   # idx[t] = r10
    
    inc %r9
    jmp .query_loop
    
.done:
    ret
