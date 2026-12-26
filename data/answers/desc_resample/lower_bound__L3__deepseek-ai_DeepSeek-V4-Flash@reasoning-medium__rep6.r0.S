.text
.globl lower_bound
.type lower_bound, @function

// void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
// rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // save parameters in callee-saved registers
    movq %rdi, %r12   // n
    movq %rsi, %r13   // sorted
    movq %rdx, %r14   // q
    movq %rcx, %r15   // keys
    movq %r8, %rbx    // idx

    xorl %r8d, %r8d   // i = 0

.Lloop_i:
    cmpq %r14, %r8          // i >= q ?
    jge .Lend

    // load key
    movq (%r15,%r8,8), %r9  // key = keys[i]

    // binary search: lo = 0, hi = n
    xorl %edi, %edi         // lo = 0
    movq %r12, %rsi         // hi = n

.Lbinsearch:
    cmpq %rsi, %rdi          // lo < hi ?
    jge .Lfound

    // mid = lo + (hi - lo) / 2
    movq %rdi, %rax         // rax = lo
    movq %rsi, %rdx         // rdx = hi
    subq %rdi, %rdx         // rdx = hi - lo
    shrq %rdx               // rdx = (hi - lo) / 2
    addq %rdx, %rax         // rax = mid

    // compare sorted[mid] with key
    movq (%r13,%rax,8), %rcx // sorted[mid]
    cmpq %r9, %rcx           // sorted[mid] < key ?
    jl .Lless

    // else hi = mid
    movq %rax, %rsi
    jmp .Lbinsearch

.Lless:
    leaq 1(%rax), %rdi      // lo = mid + 1
    jmp .Lbinsearch

.Lfound:
    // store result
    movq %rdi, (%rbx,%r8,8)
    incq %r8
    jmp .Lloop_i

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size lower_bound, .-lower_bound
