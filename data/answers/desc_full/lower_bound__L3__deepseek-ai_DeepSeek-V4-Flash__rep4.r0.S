.globl lower_bound
.text

lower_bound:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Parameters:
    # rdi = n
    # rsi = sorted pointer
    # rdx = q
    # rcx = keys pointer
    # r8  = idx pointer
    
    # Save registers
    movq %rdi, %r12        # n
    movq %rsi, %r13        # sorted
    movq %rdx, %r14        # q
    movq %rcx, %r15        # keys
    movq %r8, %rbx         # idx
    
    # Process each key
    xorq %r9, %r9          # loop counter i = 0
    
loop_start:
    cmpq %r14, %r9
    jge loop_end            # if i >= q, exit
    
    # Load current key
    movq (%r15,%r9,8), %rax   # key = keys[i]
    
    # Binary search for lower_bound
    xorq %r10, %r10        # low = 0
    movq %r12, %r11        # high = n
    
search_loop:
    cmpq %r11, %r10
    jge search_done         # low >= high, exit
    
    # Compute mid = (low + high) / 2
    movq %r10, %rdx
    addq %r11, %rdx
    shrq $1, %rdx          # rdx = mid
    
    # Compare key with sorted[mid]
    movq (%r13,%rdx,8), %rcx   # sorted[mid]
    cmpq %rax, %rcx
    jl less_than
    # sorted[mid] >= key, search left half
    movq %rdx, %r11        # high = mid
    jmp next_search
    
less_than:
    # sorted[mid] < key, search right half
    leaq 1(%rdx), %r10     # low = mid + 1
    
next_search:
    jmp search_loop

search_done:
    # Found position = low (r10)
    movq %r10, (%rbx,%r9,8)   # idx[i] = low
    
    # Next iteration
    incq %r9
    jmp loop_start

loop_end:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
