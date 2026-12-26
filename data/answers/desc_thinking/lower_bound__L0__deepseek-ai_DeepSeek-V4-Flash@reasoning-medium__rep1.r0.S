    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    // preserve callee-saved registers we use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    // save parameters in callee-saved registers
    mov %rdi, %r12          // n
    mov %rsi, %r13          // sorted
    mov %rdx, %r14          // q
    mov %rcx, %r15          // keys
    mov %r8, %rbx           // idx

    xor %r10d, %r10d        // t = 0
.Louter:
    cmp %r14, %r10
    jge .Lend

    // load key = keys[t]
    mov (%r15,%r10,8), %r9

    // binary search : lo = rax, hi = rdx
    xor %eax, %eax          // lo = 0
    mov %r12, %rdx          // hi = n

.Linner:
    cmp %rdx, %rax
    jge .Ldone_inner

    // mid = lo + (hi - lo) / 2
    mov %rdx, %rcx          // rcx = hi
    sub %rax, %rcx          // rcx = hi - lo
    shr %rcx                // rcx = (hi - lo) / 2
    add %rax, %rcx          // rcx = mid

    // load sorted[mid]
    mov (%r13,%rcx,8), %r8

    cmp %r9, %r8            // compare sorted[mid] with key
    jl .Lless

    // sorted[mid] >= key  →  hi = mid
    mov %rcx, %rdx
    jmp .Linner

.Lless:
    // sorted[mid] < key   →  lo = mid + 1
    mov %rcx, %rax
    inc %rax
    jmp .Linner

.Ldone_inner:
    // idx[t] = lo
    mov %rax, (%rbx,%r10,8)
    inc %r10
    jmp .Louter

.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size lower_bound, .-lower_bound
