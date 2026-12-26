.text
.globl lower_bound

lower_bound:
    # rdi = n (number of elements in sorted)
    # rsi = sorted (pointer to sorted array of longs)
    # rdx = q (number of keys)
    # rcx = keys (pointer to keys array of longs)
    # r8 = idx (pointer to output array of longs)
    
    xorq %r9, %r9           # r9 = 0 (key index)

.loop_keys:
    cmpq %rdx, %r9          # compare key index with q
    jge .done               # if r9 >= q, done with all keys
    
    movq (%rcx, %r9, 8), %r10  # r10 = keys[r9]
    
    xorq %r11, %r11         # r11 = 0 (left = 0)
    movq %rdi, %rax         # rax = n (right = n)
    
.binary_search_loop:
    cmpq %rax, %r11         # compare left with right
    jge .search_done        # if left >= right, binary search done
    
    movq %r11, %rbx
    addq %rax, %rbx
    shrq $1, %rbx           # rbx = (left + right) / 2 = mid
    
    movq (%rsi, %rbx, 8), %r12  # r12 = sorted[mid]
    cmpq %r10, %r12         # compare sorted[mid] with key
    jge .update_right       # if sorted[mid] >= key
    
    # sorted[mid] < key, so left = mid + 1
    leaq 1(%rbx), %r11
    jmp .binary_search_loop
    
.update_right:
    # sorted[mid] >= key, so right = mid
    movq %rbx, %rax
    jmp .binary_search_loop
    
.search_done:
    movq %r11, (%r8, %r9, 8)  # idx[r9] = left (the lower bound)
    
    incq %r9                # process next key
    jmp .loop_keys
    
.done:
    ret
