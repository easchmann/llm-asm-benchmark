    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    // Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Copy arguments to preserved registers
    movq %rdi, %r12          // n
    movq %rsi, %r13          // sorted
    movq %rdx, %r14          // q
    movq %rcx, %r15          // keys
    movq %r8, %rbp           // idx

    // i = 0
    xorq %r8, %r8            // i loop counter

.Lloop_start:
    cmpq %r14, %r8           // i < q ?
    jge .Ldone

    // key = keys[i]
    movq (%r15,%r8,8), %rax

    // Binary search: lo in r10, hi in r11
    xorl %r10d, %r10d        // lo = 0
    movq %r12, %r11          // hi = n

.Lbin_loop:
    cmpq %r11, %r10          // lo < hi ?
    jge .Lbin_done

    // mid = lo + (hi - lo) / 2
    movq %r11, %r9
    subq %r10, %r9           // hi - lo
    shrq $1, %r9             // (hi - lo) / 2
    addq %r10, %r9           // mid

    // if sorted[mid] < key, lo = mid + 1
    cmpq %rax, (%r13,%r9,8)  // sorted[mid] - key
    jl .Lset_lo

    // else hi = mid
    movq %r9, %r11
    jmp .Lbin_loop

.Lset_lo:
    leaq 1(%r9), %r10        // lo = mid + 1
    jmp .Lbin_loop

.Lbin_done:
    // idx[i] = lo
    movq %r10, (%rbp,%r8,8)

    incq %r8                 // i++
    jmp .Lloop_start

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size lower_bound, .-lower_bound
