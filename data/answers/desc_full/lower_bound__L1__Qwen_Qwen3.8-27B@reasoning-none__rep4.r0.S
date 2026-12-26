.text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    # System V x86-64 calling convention:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdx, %r12  # r12 = q (number of queries)
    movq %rcx, %r13  # r13 = keys
    movq %r8,  %r14  # r14 = idx
    movq %rsi, %r15  # r15 = sorted
    movq %rdi, %rbx  # rbx = n

    # Loop over queries
    # rax = t (query index), from 0 to q-1
    xorl %eax, %eax  # t = 0

query_loop:
    cmpq %r12, %rax
    jge  query_done

    # Load keys[t]
    movq (%r13, %rax, 8), %rcx  # rcx = keys[t]

    # Binary search for lower_bound in sorted[0..n-1]
    # We want the smallest i such that sorted[i] >= rcx
    # lo = 0, hi = n
    movq %rbx, %r12  # r12 = hi (temp, will restore? No, we saved q in r12... wait)
    
    # Oops, I used r12 for q. Let me reorganize registers.
    # Let me use different register assignments.
    
    # Actually let me restart with cleaner register usage:
    # After saving:
    # rbx = n
    # r12 = q
    # r13 = keys
    # r14 = idx
    # r15 = sorted
    
    # For binary search, I need:
    # rax = t (query index)
    # rcx = keys[t]
    # rdi = lo (will modify)
    # rsi = hi (will modify) -- but rsi was sorted, saved in r15
    # So I can use rdi and rsi for lo/hi since sorted is in r15
    
    # Let me redo:
    # rax = t
    # rcx = key value
    # rdi = lo
    # rsi = hi
    # Use r8, r9, r10, r11 as temporaries if needed

    # Restore proper values:
    # r15 = sorted, rbx = n
    # r12 = q, r13 = keys, r14 = idx
    
    # For binary search:
    # lo in rdi, hi in rsi
    # key in rcx
    # sorted in r15
    
    movq %rbx, %rsi  # rsi = hi = n
    xorl %edi, %edi  # rdi = lo = 0
    
    # Binary search: find smallest i in [0, n] such that sorted[i] >= key
    # while (lo < hi) {
    #   mid = (lo + hi) / 2
    #   if (sorted[mid] >= key) hi = mid
    #   else lo = mid + 1
    # }
    # result = lo
    
    bsearch_loop:
    cmpq %rsi, %rdi
    jge  bsearch_done
    # Compute mid = (lo + hi) >> 1
    movq %rdi, %r8
    addq %rsi, %r8
    sarq $1, %r8  # r8 = mid
    
    # Load sorted[mid]
    movq (%r15, %r8, 8), %r9  # r9 = sorted[mid]
    
    # Compare: if sorted[mid] >= key, then hi = mid, else lo = mid + 1
    cmpq %rcx, %r9
    jge  bsearch_go_hi
    # sorted[mid] < key, so lo = mid + 1
    addq $1, %r8
    movq %r8, %rdi
    jmp  bsearch_loop
    bsearch_go_hi:
    movq %r8, %rsi
    
    jmp  bsearch_loop
    
    bsearch_done:
    # rdi = result (lower_bound index)
    movq %rdi, (%r14, %rax, 8)  # idx[t] = result
    
    # Next query
    addq $1, %rax
    jmp  query_loop
    
    query_done:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size lower_bound, .-lower_bound
