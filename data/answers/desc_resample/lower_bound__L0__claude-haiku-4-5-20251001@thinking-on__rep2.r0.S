.globl lower_bound
lower_bound:
    # Parameters (System V calling convention):
    # %rdi = n (number of elements in sorted array)
    # %rsi = sorted (pointer to sorted array)
    # %rdx = q (number of keys)
    # %rcx = keys (pointer to keys array)
    # %r8 = idx (pointer to output array)
    
    # Preserve callee-saved registers
    pushq %r12
    pushq %r13
    pushq %r14
    
    # Outer loop: iterate through q keys
    xorq %r9, %r9                   # t = 0
    
.loop_keys:
    cmpq %rdx, %r9                  # if t >= q, exit
    jge .done
    
    movq (%rcx, %r9, 8), %r10       # r10 = keys[t]
    
    # Binary search: find lower bound
    xorq %r11, %r11                 # lo = 0
    movq %rdi, %r12                 # hi = n
    
.loop_search:
    cmpq %r12, %r11                 # if lo >= hi, search complete
    jge .search_done
    
    # Calculate mid = lo + (hi - lo) / 2
    movq %r12, %r13                 # r13 = hi
    subq %r11, %r13                 # r13 = hi - lo
    shrq $1, %r13                   # r13 = (hi - lo) / 2
    addq %r11, %r13                 # r13 = mid
    
    movq (%rsi, %r13, 8), %r14      # r14 = sorted[mid]
    
    # Check if sorted[mid] < keys[t]
    cmpq %r10, %r14
    jl .update_lo
    
    # else: hi = mid
    movq %r13, %r12
    jmp .loop_search
    
.update_lo:
    # lo = mid + 1
    leaq 1(%r13), %r11
    jmp .loop_search
    
.search_done:
    # Store result: idx[t] = lo
    movq %r11, (%r8, %r9, 8)
    
    # Move to next key
    incq %r9
    jmp .loop_keys
    
.done:
    # Restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    ret
