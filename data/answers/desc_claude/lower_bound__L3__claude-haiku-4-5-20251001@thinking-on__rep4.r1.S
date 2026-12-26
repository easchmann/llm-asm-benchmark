.globl lower_bound

.text
lower_bound:
    pushq %r12
    
    xorq %r9, %r9                 # key_index = 0
    
.key_loop:
    cmpq %rdx, %r9                # while (key_index < q)
    jge .done
    
    movq (%rcx, %r9, 8), %r10     # load keys[key_index]
    
    # Binary search setup
    xorq %r11, %r11               # left = 0
    movq %rdi, %rax               # right = n
    
.binary_search:
    cmpq %rax, %r11               # while (left < right)
    jge .search_done
    
    # Calculate mid = (left + right) / 2
    movq %r11, %r12
    addq %rax, %r12
    shrq $1, %r12
    
    # Load sorted[mid] and compare with key
    cmpq %r10, (%rsi, %r12, 8)    # if (sorted[mid] >= key)
    jge .update_right
    
    # sorted[mid] < key: search right half
    leaq 1(%r12), %r11
    jmp .binary_search
    
.update_right:
    # sorted[mid] >= key: search left half
    movq %r12, %rax
    jmp .binary_search
    
.search_done:
    # Store lower_bound index
    movq %r11, (%r8, %r9, 8)
    
    # Move to next key
    incq %r9
    jmp .key_loop
    
.done:
    popq %r12
    ret
