    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    // rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

    xorq %r9, %r9                  // t = 0

loop_queries:
    cmpq %rdx, %r9
    jge end

    // lo = 0, hi = n
    xorq %r10, %r10
    movq %rdi, %r11

    // key = keys[t] (hoisted)
    movq (%rcx, %r9, 8), %rax

loop_search:
    cmpq %r11, %r10
    jge found

    // mid = (hi - lo) / 2 + lo
    pushq %rax
    movq %r11, %rax
    subq %r10, %rax
    shrq $1, %rax
    addq %r10, %rax
    popq %rax

    // val = sorted[mid]
    movq (%rsi, %rax, 8), %r12

    cmpq %r13, %r12
    jge ge

lt:
    leaq 1(%rax), %r10
    jmp loop_search
ge:
    movq %rax, %r11
    jmp loop_search

found:
    movq %r10, (%r8, %r9, 8)
    incq %r9
    jmp loop_queries

end:
    ret
