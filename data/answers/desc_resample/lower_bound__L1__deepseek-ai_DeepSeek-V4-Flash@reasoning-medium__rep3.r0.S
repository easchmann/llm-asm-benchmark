.text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    // Save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Store arguments in callee-saved registers
    movq %rdi, %r12          // n
    movq %rsi, %r13          // sorted
    movq %rdx, %r14          // q
    movq %rcx, %r15          // keys
    movq %r8, %rbx           // idx

    xorl %r9d, %r9d          // t = 0

.Lloop_query:
    cmpq %r14, %r9
    jge .Ldone

    // key = keys[t]
    movq (%r15,%r9,8), %r10

    // Binary search: low = 0, high = n
    xorl %r11d, %r11d        // low = 0
    movq %r12, %rax          // high = n

.Lsearch:
    cmpq %rax, %r11
    jge .Lstore

    // mid = low + ((high - low) >> 1)
    movq %rax, %rdx          // rdx = high
    subq %r11, %rdx          // rdx = high - low
    shrq $1, %rdx            // rdx = (high - low) / 2
    addq %r11, %rdx          // rdx = low + rdx == mid

    // Compare sorted[mid] with key
    movq (%r13,%rdx,8), %rcx // rcx = sorted[mid]
    cmpq %r10, %rcx          // compare signed: sorted[mid] - key
    jl .Llow

    // sorted[mid] >= key -> high = mid
    movq %rdx, %rax
    jmp .Lsearch

.Llow:
    // sorted[mid] < key -> low = mid + 1
    leaq 1(%rdx), %r11
    jmp .Lsearch

.Lstore:
    // idx[t] = low
    movq %r11, (%rbx,%r9,8)
    incq %r9
    jmp .Lloop_query

.Ldone:
    // Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size lower_bound, .-lower_bound
