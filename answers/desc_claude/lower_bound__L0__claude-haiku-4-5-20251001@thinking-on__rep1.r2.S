.globl lower_bound
lower_bound:
    xorq %r9, %r9          # t = 0
    
.query_loop:
    cmpq %rdx, %r9         # if t >= q, we're done
    jge .finish
    
    movq (%rcx, %r9, 8), %r10  # r10 = keys[t]
    
    xorq %r11, %r11        # lo = 0
    movq %rdi, %rax        # hi = n
    
.binary_loop:
    cmpq %r11, %rax        # if lo >= hi, exit binary search
    jle .search_done
    
    movq %rax, %rdx        # rdx = hi
    subq %r11, %rdx        # rdx = hi - lo
    shrq $1, %rdx          # rdx = (hi - lo) / 2
    addq %r11, %rdx        # rdx = lo + (hi - lo) / 2 = mid
    
    movq (%rsi, %rdx, 8), %rcx  # rcx = sorted[mid]
    
    cmpq %r10, %rcx        # compare sorted[mid] with keys[t]
    jge .no_increment      # if sorted[mid] >= keys[t], jump
    
    movq %rdx, %r11        # lo = mid
    incq %r11              # lo = mid + 1
    jmp .binary_loop
    
.no_increment:
    movq %rdx, %rax        # hi = mid
    jmp .binary_loop
    
.search_done:
    movq %r11, (%r8, %r9, 8)    # idx[t] = lo
    
    incq %r9               # t++
    jmp .query_loop
    
.finish:
    ret
