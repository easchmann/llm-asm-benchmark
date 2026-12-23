    .text
    .globl lower_bound
lower_bound:
    // rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    movq %rdi, %r14               // r14 = n (preserve n)

    xorq %r12, %r12               // t = 0

loop_queries:
    cmpq %rdx, %r12
    jge end

    // key = keys[t]
    movq (%rcx, %r12, 8), %rax    // rax = key

    xorq %r9, %r9                 // lo = 0
    movq %r14, %r10               // hi = n

    // compute initial mid = (hi - lo)/2 + lo = hi/2 (since lo=0)
    movq %r10, %r11
    shrq $1, %r11                 // r11 = hi/2 = mid

loop_search:
    // check lo < hi
    cmpq %r10, %r9
    jge done_search

    // compute mid = lo + (hi - lo)/2
    movq %r10, %r11
    subq %r9, %r11               // r11 = hi - lo
    shrq $1, %r11               // r11 = (hi - lo)/2
    addq %r9, %r11               // r11 = mid

    // load sorted[mid]
    movq (%rsi, %r11, 8), %rbx   // rbx = sorted[mid]

    // compare sorted[mid] < key
    cmpq %rax, %rbx
    jge ge_case

    // sorted[mid] < key => lo = mid + 1
    leaq 1(%r11), %r9
    jmp loop_search

ge_case:
    // sorted[mid] >= key => hi = mid
    movq %r11, %r10
    jmp loop_search

done_search:
    // store idx[t] = lo
    movq %r9, (%r8, %r12, 8)

    incq %r12
    jmp loop_queries

end:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
