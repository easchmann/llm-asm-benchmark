.globl lower_bound
lower_bound:
    // Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Copy arguments to callee-saved registers
    movq %rdi, %rbx     // n
    movq %rsi, %r12     // sorted
    movq %rdx, %r13     // q
    movq %rcx, %r14     // keys
    movq %r8,  %r15     // idx

    // If q <= 0, skip the loop (though q >= 1 per problem)
    testq %r13, %r13
    jle  .Ldone

    // Initialize loop counter t = 0
    xorq %r10, %r10     // t in %r10

    .Louter_loop:
        // key = keys[t]
        movq (%r14,%r10,8), %r9

        // Binary search: lo = 0, hi = n
        xorl %r11d, %r11d       // lo = 0
        movq %rbx, %r8          // hi = n

        .Linner_loop:
            cmpq %r8, %r11
            jge .Linner_done    // lo >= hi -> exit

            // mid = (lo + hi) / 2
            movq %r11, %rax
            addq %r8, %rax
            shrq $1, %rax       // mid in %rax

            // Compare sorted[mid] with key
            movq (%r12,%rax,8), %rcx
            cmpq %r9, %rcx
            jl .Lif_less
                // sorted[mid] >= key -> hi = mid
                movq %rax, %r8
                jmp .Linner_loop
            .Lif_less:
                // sorted[mid] < key -> lo = mid + 1
                leaq 1(%rax), %r11
                jmp .Linner_loop

        .Linner_done:
            // idx[t] = lo
            movq %r11, (%r15,%r10,8)

            // t++
            incq %r10
            cmpq %r13, %r10
            jl  .Louter_loop

    .Ldone:
        // Restore callee-saved registers
        popq %r15
        popq %r14
        popq %r13
        popq %r12
        popq %rbx
        ret
