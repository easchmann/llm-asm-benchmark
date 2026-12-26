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
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save arguments
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = sorted
    movq %rdx, %r14        # r14 = q
    movq %rcx, %r15        # r15 = keys
    # r8 already has idx
    
    xorq %rbx, %rbx        # rbx = current key index
    
.loop_keys:
    cmpq %r14, %rbx
    jge .done
    
    # Load current key
    movq (%r15, %rbx, 8), %rax  # rax = keys[rbx]
    
    # Binary search in sorted array
    # left = 0, right = n
    xorq %r9, %r9          # r9 = left = 0
    movq %r12, %r10        # r10 = right = n
    
.binary_search:
    cmpq %r10, %r9
    jge .bs_done
    
    # mid = (left + right) / 2
    movq %r9, %r11
    addq %r10, %r11
    shrq $1, %r11          # r11 = mid
    
    # Load sorted[mid]
    movq (%r13, %r11, 8), %rcx  # rcx = sorted[mid]
    
    # Compare sorted[mid] with key (rax)
    cmpq %rax, %rcx
    jl .bs_move_left    # if sorted[mid] < key, move left pointer
    
    # sorted[mid] >= key, so we move right pointer
    movq %r11, %r10        # right = mid
    jmp .binary_search
    
.bs_move_left:
    # sorted[mid] < key, so we move left pointer
    leaq 1(%r11), %r9   # left = mid + 1
    jmp .binary_search
    
.bs_done:
    # r9 now contains the lower_bound position
    movq %r9, (%r8, %rbx, 8)    # idx[rbx] = r9
    
    incq %rbx
    jmp .loop_keys
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
