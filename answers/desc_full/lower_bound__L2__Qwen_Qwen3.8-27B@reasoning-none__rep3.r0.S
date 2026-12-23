    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # %rdi = n
    # %rsi = sorted
    # %rdx = q
    # %rcx = keys
    # %r8  = idx
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11
    
    movq %rdi, %r12      # r12 = n
    movq %rsi, %r13      # r13 = sorted
    movq %rdx, %r14      # r14 = q
    movq %rcx, %r15      # r15 = keys
    movq %r8, %r11       # r11 = idx
    
    xorl %eax, %eax      # eax = t (index into keys/idx)
.Louter_loop:
    cmpq %rax, %r14
    jge .Lall_done
    
    movq (%r15,%rax,8), %r10   # r10 = key = keys[t]
    
    # Binary search: find smallest i in [0,n] such that sorted[i] >= r10 (or i=n)
    # lo = 0, hi = n
    xorq %rcx, %rcx        # rcx = lo = 0
    movq %r12, %rdx        # rdx = hi = n
    
.Lbin_search:
    cmpq %rcx, %rdx
    jge .Lbin_done
    
    # mid = lo + ((hi - lo) >> 1)
    # Compute hi - lo
    # Use %r9 as temp
    movq %rdx, %r9
    subq %rcx, %r9         # r9 = hi - lo
    shrq $1, %r9           # r9 = (hi - lo) >> 1
    addq %rcx, %r9         # r9 = mid
    
    # sorted[mid]
    movq (%r13,%r9,8), %r8
    
    # if sorted[mid] >= key, then hi = mid; else lo = mid + 1
    cmpq %r10, %r8
    jge .Lgo_left
    
    # lo = mid + 1
    addq $1, %r9
    movq %r9, %rcx
    jmp .Lbin_search
    
.Lgo_left:
    # hi = mid
    movq %r9, %rdx
    jmp .Lbin_search
    
.Lbin_done:
    # lo = rcx is the answer
    movq %rcx, (%r11,%rax,8)
    
    incq %rax
    jmp .Louter_loop

.Lall_done:
    popq %r11
    popq %r10
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

    .size lower_bound, .-lower_bound
