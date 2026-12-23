.globl lower_bound

lower_bound:
    # Arguments (System V x86-64 calling convention):
    # rdi = n (number of elements in sorted array)
    # rsi = sorted (pointer to sorted array)
    # rdx = q (number of queries)
    # rcx = keys (pointer to query keys)
    # r8 = idx (pointer to output indices)
    
    push %r12                   # save callee-saved register
    push %r13                   # save callee-saved register
    
    test %rdx, %rdx             # check if q <= 0
    jle .done
    
    xor %r10, %r10              # r10 = t (current query index)
    
.query_loop:
    cmp %r10, %rdx              # compare t with q
    jle .done                   # if t >= q, we're done
    
    # Load current query key: keys[t]
    mov (%rcx, %r10, 8), %r11   # r11 = keys[t]
    
    # Binary search initialization
    xor %rax, %rax              # rax = left = 0
    mov %rdi, %r9               # r9 = right = n
    
.binary_search:
    cmp %rax, %r9               # compare left with right
    jle .binary_search_done     # if left >= right, exit binary search
    
    # Calculate mid = (left + right) / 2
    lea (%rax, %r9), %r12       # r12 = left + right
    shr $1, %r12                # r12 = mid (divide by 2)
    
    # Load sorted[mid]
    mov (%rsi, %r12, 8), %r13   # r13 = sorted[mid]
    
    # Compare sorted[mid] with keys[t]
    cmp %r11, %r13              # compare keys[t] with sorted[mid]
    jl .move_left               # if sorted[mid] < keys[t], go left
    
    # sorted[mid] >= keys[t], so move right boundary
    mov %r12, %r9               # right = mid
    jmp .binary_search
    
.move_left:
    # sorted[mid] < keys[t], so move left boundary
    lea 1(%r12), %rax           # left = mid + 1
    jmp .binary_search
    
.binary_search_done:
    # rax now contains the lower bound index
    # Store result in idx[t]
    mov %rax, (%r8, %r10, 8)
    
    # Move to next query
    add $1, %r10
    jmp .query_loop
    
.done:
    pop %r13                    # restore r13
    pop %r12                    # restore r12
    ret
