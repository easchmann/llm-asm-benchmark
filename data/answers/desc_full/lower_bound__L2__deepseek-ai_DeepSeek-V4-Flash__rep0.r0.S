    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Input:
    #   rdi = n
    #   rsi = sorted
    #   rdx = q
    #   rcx = keys
    #   r8  = idx
    #
    # For each key, find lower bound in sorted array.
    # We implement in scalar for clarity; this can be adapted for vectorization.
    
    # Save callee-saved registers (System V)
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # rbx = n
    movq %rdi, %rbx
    # r12 = sorted
    movq %rsi, %r12
    # r13 = q
    movq %rdx, %r13
    # r14 = keys
    movq %rcx, %r14
    # r15 = idx
    movq %r8, %r15
    
    # Outer loop over keys
    xorq %rbp, %rbp          # t = 0
.Lkey_loop:
    cmpq %r13, %rbp
    jge .Ldone
    
    # Load key value
    movq (%r14,%rbp,8), %rax   # rax = keys[t]
    
    # Binary search in sorted[0..n-1]
    xorl %ecx, %ecx           # lo = 0
    movq %rbx, %rdx           # hi = n
    
.Lsearch:
    cmpq %rdx, %rcx
    jge .Lfound               # lo >= hi -> found
    
    # mid = lo + (hi - lo) / 2
    movq %rdx, %rsi
    subq %rcx, %rsi           # rsi = hi - lo
    shrq %rsi                 # rsi = (hi-lo)/2
    addq %rcx, %rsi           # rsi = mid
    
    # Compare sorted[mid] with key
    movq (%r12,%rsi,8), %rdi   # rdi = sorted[mid]
    cmpq %rax, %rdi
    jge .Lgo_left             # if sorted[mid] >= key, go left
    
    # else go right: lo = mid + 1
    leaq 1(%rsi), %rcx
    jmp .Lsearch
    
.Lgo_left:
    movq %rsi, %rdx           # hi = mid
    jmp .Lsearch
    
.Lfound:
    movq %rcx, (%r15,%rbp,8)  # idx[t] = lo
    
    incq %rbp
    jmp .Lkey_loop
    
.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size lower_bound, .-lower_bound
