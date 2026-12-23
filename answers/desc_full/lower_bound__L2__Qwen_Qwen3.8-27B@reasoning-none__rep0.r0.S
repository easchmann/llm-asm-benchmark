.text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
    # SysV: %rdi=n, %rsi=sorted, %rdx=q, %rcx=keys, %r8=idx
    
    # Save callee-saved registers we'll use
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    
    # Set up frame pointer (optional, but good practice)
    movq %rsp, %rbp
    
    # Arguments:
    # %rdi = n
    # %rsi = sorted
    # %rdx = q
    # %rcx = keys
    # %r8  = idx
    
    # Check edge case: n == 0, in which case all idx_t = 0
    testq %rdi, %rdi
    jle .n_is_zero_or_negative
    
    # If q == 0, nothing to do
    testq %rdx, %rdx
    jle .q_is_zero
    
    # Set up registers for the outer loop over t
    # %r12 = n
    # %r13 = sorted pointer
    # %r14 = q
    # %r15 = keys pointer
    # %rbx = idx pointer
    movq %rdi, %r12      # n
    movq %rsi, %r13      # sorted
    movq %rdx, %r14      # q
    movq %rcx, %r15      # keys
    movq %r8, %rbx       # idx
    
    # Main loop over t = 0, 1, ..., q-1
.outer_loop:
    # Load keys[t]
    movq (%r15), %r11    # %r11 = keys[t]
    addq $8, %r15
        
    # Binary search: find first index i such that sorted[i] >= keys[t]
    # low = 0, high = n
    # We want the smallest i in [0, n] such that (i == n) or (sorted[i] >= keys[t])
    
    # Use standard lower_bound binary search
    # lo = 0, hi = n
    # While lo < hi:
    #     mid = (lo + hi) / 2
    #     if sorted[mid] < key: lo = mid + 1
    #     else: hi = mid
    # Answer is lo
    
    movq $0, %r10       # lo = 0
    movq %r12, %r9      # hi = n
    
    # If n == 0, the answer is 0 (but we already handled n <= 0)
    
.binsearch:
    # Check if lo >= hi
    cmpq %r10, %r9
    jge .binsearch_done
    
    # mid = (lo + hi) / 2
    # lo and hi are non-negative, so we can use unsigned arithmetic
    addq %r9, %r10      # %r10 = lo + hi
    shrq $1, %r10       # %r10 = mid = (lo + hi) / 2
    
    # Compare sorted[mid] with key
    # sorted is at %r13, mid is in %r10 (index, so offset is 8 * mid)
    movq %r10, %rax
    imulq $8, %rax      # %rax = mid * 8
    movq (%r13, %rax), %rax   # %rax = sorted[mid]
    
    # if sorted[mid] < key, then lo = mid + 1
    # else hi = mid
    cmpq %r11, %rax     # compare sorted[mid] with key
    jl .go_left
    # sorted[mid] >= key, so hi = mid
    movq %r10, %r9
    jmp .binsearch
.go_left:
    # sorted[mid] < key, so lo = mid + 1
    incq %r10
    jmp .binsearch
.binsearch_done:
    # Answer is %r10 (lo)
    
    # Store into idx[t]
    movq %r10, (%rbx)
    addq $8, %rbx
    
    # Loop
    decq %r14
    jg .outer_loop
    
    jmp .done
    
.n_is_zero_or_negative:
    # All idx_t = 0
    testq %rdx, %rdx
    jle .q_is_zero
    
    # Initialize idx[0..q-1] = 0
    # %rdx = q, %rcx = keys (unused), %r8 = idx
    movq %r8, %rax      # %rax = idx pointer
    xorq %rcx, %rcx     # value to store = 0
    movq %rdx, %rbx     # %rbx = q
.init_loop:
    movq %rcx, (%rax)
    addq $8, %rax
    decq %rbx
    jg .init_loop
    
.done:
    # Restore frame
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    
.q_is_zero:
    # Nothing to do
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size lower_bound, .-lower_bound
