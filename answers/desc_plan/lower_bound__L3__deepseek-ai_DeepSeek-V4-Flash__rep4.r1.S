    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments into callee-saved registers
    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = sorted
    movq %rdx, %r14          # r14 = q
    movq %rcx, %r15          # r15 = keys
    movq %r8, %rbx           # rbx = idx

    # Main loop: process keys one at a time (safer than vectorized)
    xorl %eax, %eax          # k = 0 (index for keys)
    
.Lkey_loop:
    cmpq %r14, %rax          # k >= q?
    jge .Ldone

    # Load key
    movq (%r15,%rax,8), %rcx # key = keys[k]
    
    # Binary search for this key
    xorl %esi, %esi          # lo = 0
    movq %r12, %rdi          # hi = n
    
.Lsearch:
    cmpq %rsi, %rdi          # lo >= hi?
    jbe .Lstore_result
    
    # mid = (lo + hi) >> 1
    leaq (%rsi,%rdi), %r8
    shrq %r8
    
    # Load sorted[mid]
    movq (%r13,%r8,8), %r9   # r9 = sorted[mid]
    
    # Compare sorted[mid] < key?
    cmpq %rcx, %r9
    jge .Lgo_hi              # if sorted[mid] >= key, go to hi=mid
    
    # sorted[mid] < key, so lo = mid + 1
    leaq 1(%r8), %rsi
    jmp .Lsearch
    
.Lgo_hi:
    movq %r8, %rdi          # hi = mid
    jmp .Lsearch
    
.Lstore_result:
    # Store result
    movq %rsi, (%rbx,%rax,8)
    incq %rax               # k++
    jmp .Lkey_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size lower_bound, .-lower_bound
