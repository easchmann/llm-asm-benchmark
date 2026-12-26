.globl lower_bound
.type lower_bound, @function

lower_bound:
    # rdi = n (size of sorted array)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of keys)
    # rcx = keys (pointer to keys array)
    # r8 = idx (pointer to output array)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # r12 = n
    # r13 = sorted
    # r14 = q
    # r15 = keys
    # rbx will be used for idx pointer
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = sorted
    mov %rdx, %r14          # r14 = q
    mov %rcx, %r15          # r15 = keys
    mov %r8, %rbx           # rbx = idx
    
    # Loop through each key
    xor %r9, %r9            # r9 = key index
    
.key_loop:
    cmp %r14, %r9           # if key index >= q, we're done
    jge .done
    
    # Load current key
    mov (%r15, %r9, 8), %rax  # rax = keys[r9]
    
    # Binary search for lower_bound
    # left = 0, right = n
    xor %r10, %r10          # r10 = left
    mov %r12, %r11          # r11 = right
    
.binary_search:
    cmp %r11, %r10          # if left >= right, we found the position
    jge .search_done
    
    # mid = (left + right) / 2
    mov %r10, %rcx
    add %r11, %rcx
    shr $1, %rcx            # rcx = mid
    
    # Load sorted[mid]
    mov (%r13, %rcx, 8), %rdx  # rdx = sorted[mid]
    
    # Compare sorted[mid] with key (rax)
    cmp %rax, %rdx
    jl .mid_less            # if sorted[mid] < key
    
    # sorted[mid] >= key, search in left half
    mov %rcx, %r11          # right = mid
    jmp .binary_search
    
.mid_less:
    # sorted[mid] < key, search in right half
    lea 1(%rcx), %r10       # left = mid + 1
    jmp .binary_search
    
.search_done:
    # r10 now contains the lower_bound position
    mov %r10, (%rbx, %r9, 8)  # idx[r9] = r10
    
    # Move to next key
    inc %r9
    jmp .key_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
