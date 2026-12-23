    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Arguments (System V x86-64):
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx       # rbx = n
    movq %rsi, %r12       # r12 = sorted
    movq %rdx, %r13       # r13 = q
    movq %rcx, %r14       # r14 = keys
    movq %r8, %r15        # r15 = idx

    # If q == 0, just return
    cmpq $0, %r13
    je .Lend

    # Outer loop: t = 0 to q-1
    movq $0, %rbp         # rbp = t = 0

.Louter_loop:
    # Load key = keys[t]
    movq (%r14, %rbp, 8), %rcx   # rcx = key value
    
    # Binary search for lower_bound of key in sorted[0..n)
    # lo = 0, hi = n
    movq $0, %r11         # lo = 0
    movq %rbx, %r10       # hi = n

.Linner_loop:
    # while lo < hi
    cmpq %r10, %r11
    jge .Lfound

    # mid = (lo + hi) / 2
    leaq (%r11, %r10), %rax
    shrq $1, %rax         # rax = mid
    
    # Compare sorted[mid] with key
    movq (%r12, %rax, 8), %rax   # rax = sorted[mid]
    
    # if sorted[mid] >= key, then hi = mid, else lo = mid + 1
    cmpq %rcx, %rax       # compare key with sorted[mid]
    jge .Lsearch_left     # if key <= sorted[mid], search left (hi = mid)
    
    # sorted[mid] < key, so lo = mid + 1
    addq $1, %r11         # lo = mid + 1
    jmp .Linner_loop

.Lsearch_left:
    movq %rax, %r10       # hi = mid
    jmp .Linner_loop

.Lfound:
    # r11 = lo = lower_bound index
    # Store idx[t] = r11
    movq %r11, (%r15, %rbp, 8)

    # Increment t
    addq $1, %rbp
    cmpq %r13, %rbp
    jne .Louter_loop

.Lend:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size lower_bound, . - lower_bound
    .section .note.GNU-stack,"",%progbits
