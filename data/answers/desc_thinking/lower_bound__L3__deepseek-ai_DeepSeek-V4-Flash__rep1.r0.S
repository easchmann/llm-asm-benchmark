    .text
    .globl lower_bound
    .type lower_bound, @function

// void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
// rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    // Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Keep arguments in callee-saved registers for stability
    movq %rdi, %r12          // n
    movq %rsi, %r13          // sorted
    movq %rdx, %r14          // q
    movq %rcx, %r15          // keys
    movq %r8, %rbx           // idx

    testq %r14, %r14
    jz   .Ldone

.Lloop:
    // Load key = keys[0] (will advance pointer later)
    movq (%r15), %r9         // key

    // Standard lower_bound binary search:
    // low = 0, high = n
    xorl %r10d, %r10d        // low
    movq %r12, %r11          // high = n

.Lbin:
    cmpq %r10, %r11
    jle  .Lwrite             // if low >= high, done

    // mid = (low + high) / 2
    movq %r10, %rax
    addq %r11, %rax
    shrq %rax               // divide by 2 (logical shift for non-negative)

    // Compare sorted[mid] with key
    movq (%r13,%rax,8), %rcx // sorted[mid]
    cmpq %r9, %rcx
    jge  .Lhigh             // if sorted[mid] >= key, move high = mid

    // else low = mid + 1
    leaq 1(%rax), %r10
    jmp  .Lbin

.Lhigh:
    movq %rax, %r11          // high = mid
    jmp  .Lbin

.Lwrite:
    movq %r10, (%rbx)        // *idx = low
    addq $8, %r15            // next key
    addq $8, %rbx            // next idx
    decq %r14
    jnz  .Lloop

.Ldone:
    // Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size lower_bound, .-lower_bound
