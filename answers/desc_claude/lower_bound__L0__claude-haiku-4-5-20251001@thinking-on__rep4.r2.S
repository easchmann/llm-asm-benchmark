.globl lower_bound
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    
    pushq %r12              # Preserve callee-saved register
    
    xorq %r9, %r9           # t = 0
    
.outer_loop:
    cmpq %rdx, %r9          # if (t >= q)
    jge .done                # break
    
    movq (%rcx,%r9,8), %rax # rax = keys[t]
    xorq %r10, %r10         # lo = 0
    movq %rdi, %r11         # hi = n
    
.search:
    cmpq %r11, %r10         # if (lo >= hi)
    jge .found              # break binary search
    
    # Compute mid = (lo + hi) / 2
    leaq (%r10,%r11), %r12  # r12 = lo + hi
    shrq $1, %r12           # r12 = (lo + hi) / 2
    
    # Compare sorted[mid] with keys[t]
    cmpq (%rsi,%r12,8), %rax # rax - sorted[mid]
    jle .search_left         # if rax <= sorted[mid], go left
    
    # rax > sorted[mid], so lo = mid + 1
    leaq 1(%r12), %r10
    jmp .search
    
.search_left:
    # rax <= sorted[mid], so hi = mid
    movq %r12, %r11
    jmp .search
    
.found:
    # Store lower bound in idx[t]
    movq %r10, (%r8,%r9,8)
    
    # Move to next key
    incq %r9
    jmp .outer_loop
    
.done:
    popq %r12               # Restore r12
    ret
