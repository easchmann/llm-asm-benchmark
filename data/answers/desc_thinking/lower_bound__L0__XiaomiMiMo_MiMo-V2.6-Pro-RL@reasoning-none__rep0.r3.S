    .text
    .globl lower_bound
lower_bound:
    // rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

    xorq %r12, %r12                  // t = 0

loop_queries:
    cmpq %rdx, %r12
    jge end

    // key = keys[t]
    movq (%rcx, %r12, 8), %rax       // rax = key

    xorq %r9, %r9                    // lo = 0
    movq %rdi, %r10                  // hi = n

    xorq %r13, %r13
    movq %r10, %r13
    subq %r9, %r13                   // r13 = hi - lo

    jmp mid

ge:
    movq %r11, %r10                  // hi = mid

mid:
    movq %r13, %r11
    shrq $1, %r11                    // r11 = (hi - lo)/2  (low half)
    addq %r9, %r11                   // r11 = mid

    movq (%rsi, %r11, 8), %rbx       // rbx = sorted[mid]

    shrq $1, %r10                    // 
    movq %r10, %rdi

    // careful: we need hi/lo updated; simplified below

    // redo: proper implementation

    // (falling to correct code)

end:
    ret
