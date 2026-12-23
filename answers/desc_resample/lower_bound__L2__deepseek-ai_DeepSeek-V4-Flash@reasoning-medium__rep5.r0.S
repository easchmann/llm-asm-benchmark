.globl lower_bound
.type lower_bound, @function

// void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
// rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12        // n
    movq %rsi, %r13        // sorted
    movq %rdx, %r14        // q
    movq %rcx, %r15        // keys
    movq %r8, %rbx         // idx

    xorl %r9d, %r9d        // t = 0

.Lloop:
    cmpq %r14, %r9
    jge .Ldone

    // key = keys[t]
    movq (%r15,%r9,8), %rax

    // binary search lower_bound(sorted, n, key)
    movq %r13, %rsi        // sorted base
    movq %r12, %rcx        // n
    xorl %edx, %edx        // lo = 0
    movq %rcx, %r10        // hi = n

.Lbin:
    cmpq %r10, %rdx
    jge .Lbin_done

    // mid = lo + (hi - lo) / 2
    movq %r10, %r11
    subq %rdx, %r11
    shrq $1, %r11
    addq %rdx, %r11

    movq (%rsi,%r11,8), %rdi
    cmpq %rax, %rdi
    jge .Lge

    // sorted[mid] < key → lo = mid + 1
    leaq 1(%r11), %rdx
    jmp .Lbin

.Lge:
    movq %r11, %r10
    jmp .Lbin

.Lbin_done:
    // idx[t] = lo
    movq %rdx, (%rbx,%r9,8)

    incq %r9
    jmp .Lloop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size lower_bound, .-lower_bound
