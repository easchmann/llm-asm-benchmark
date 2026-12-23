    .section .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Arguments:
    #   rdi = n
    #   rsi = sorted
    #   rdx = q
    #   rcx = keys
    #   r8  = idx

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Setup:
    #   r12 = n
    #   r13 = q
    #   r14 = sorted base
    #   r15 = keys base
    #   rbx = idx base
    #   rcx = i (loop counter, 0 to q-1)
    #   rax = lo (binary search)
    #   rdx = hi (binary search)
    #   r8  = mid / temporary

    movq  %rdi, %r12    # r12 = n
    movq  %rdx, %r13    # r13 = q
    movq  %rsi, %r14    # r14 = sorted
    movq  %rcx, %r15    # r15 = keys
    movq  %r8,  %rbx    # rbx = idx

    movq  $0, %rcx      # i = 0

outer_loop:
    cmpq  %r13, %rcx    # if i >= q, exit
    jge   .Ldone

    # Load key = keys[i]
    movq  (%r15, %rcx, 8), %r8   # r8 = key

    # Binary search: lo = 0, hi = n
    xorq  %rax, %rax              # rax = lo = 0
    movq  %r12, %rdx              # rdx = hi = n

    .Lbinary_search:
    cmpq  %rdx, %rax              # if lo >= hi, exit
    jge   .Lstore_result

    # mid = lo + (hi - lo) / 2
    movq  %rdx, %r8               # r8 = hi
    subq  %rax, %r8               # r8 = hi - lo
    sarq  $1, %r8                 # r8 = (hi - lo) / 2
    addq  %rax, %r8               # r8 = lo + (hi - lo) / 2 = mid

    # Load sorted[mid]
    movq  (%r14, %r8, 8), %r8     # r8 = sorted[mid]

    # Compare sorted[mid] >= key
    # key is still in... wait, we overwrote r8. Let me re-plan the registers.
    # I need to keep the key separate. Let me use rsi for key.

.Ldone_retry:
    # Actually, let me restructure to keep key in a register we don't overwrite.

.Ldone:
    # Actually I made a mistake above. Let me rewrite the function properly.
    # Let me start over in the actual implementation below.

    # Restore callee-saved registers
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret

    # Let me write the correct version from scratch.

    .section .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Arguments:
    #   rdi = n
    #   rsi = sorted
    #   rdx = q
    #   rcx = keys
    #   r8  = idx

    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %r12    # r12 = n
    movq  %rdx, %r13    # r13 = q
    movq  %rsi, %r14    # r14 = sorted
    movq  %rcx, %r15    # r15 = keys
    movq  %r8,  %rbx    # rbx = idx

    xorq  %rcx, %rcx    # i = 0

    .Louter_loop:
    cmpq  %r13, %rcx
    jge   .Lfinish

    # key = keys[i]
    movq  (%r15, %rcx, 8), %rsi   # rsi = key

    # lo = 0, hi = n
    xorq  %rax, %rax              # rax = lo = 0
    movq  %r12, %rdx              # rdx = hi = n

    .Lbinary_search:
    cmpq  %rdx, %rax
    jge   .Lstore_idx

    # mid = lo + (hi - lo) / 2
    movq  %rdx, %r8               # r8 = hi
    subq  %rax, %r8               # r8 = hi - lo
    sarq  $1, %r8                 # r8 = (hi - lo) >> 1
    addq  %rax, %r8               # r8 = lo + (hi - lo)/2 = mid

    # val = sorted[mid]
    movq  (%r14, %r8, 8), %r8     # r8 = sorted[mid]

    # if sorted[mid] >= key, hi = mid; else lo = mid + 1
    cmpq  %rsi, %r8               # compare key with sorted[mid]
    jge   .Lgo_lo                 # if key >= sorted[mid], then sorted[mid] < key, so go lo

    # sorted[mid] >= key, so hi = mid
    movq  %r8, %rdx
    jmp   .Lbinary_search

    .Lgo_lo:
    # sorted[mid] < key, so lo = mid + 1
    addq  $1, %r8
    movq  %r8, %rax

    jmp   .Lbinary_search

    .Lstore_idx:
    # idx[i] = lo
    movq  %rax, (%rbx, %rcx, 8)
    incq  %rcx
    jmp   .Louter_loop

    .Lfinish:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret

    .size lower_bound, .-lower_bound
