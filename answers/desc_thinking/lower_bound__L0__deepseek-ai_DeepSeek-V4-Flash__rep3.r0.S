    .text
    .globl lower_bound
    .type lower_bound, @function

// void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
// Arguments:
//   rdi = n
//   rsi = sorted
//   rdx = q
//   rcx = keys
//   r8  = idx

lower_bound:
    // Save non-volatile registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Move arguments into registers we can clobber
    movq    %rdi, %r13          // n
    movq    %rsi, %r14          // sorted base
    movq    %rdx, %r15          // q
    movq    %rcx, %r12          // keys base
    movq    %r8,  %rbx          // idx base

    xorl    %r10d, %r10d        // t = 0 (index over keys)

.Lloop_keys:
    cmpq    %r15, %r10
    jge     .Ldone

    movq    (%r12,%r10,8), %r11 // load keys[t]

    xorl    %eax, %eax          // lo = 0
    movq    %r13, %r9           // hi = n

.Lbinary:
    cmpq    %r9, %rax
    jge     .Lstore             // if lo >= hi

    // mid = lo + (hi - lo)/2
    movq    %r9, %rdx
    subq    %rax, %rdx          // (hi - lo)
    shrq    $1, %rdx            // divide by 2
    addq    %rax, %rdx          // mid = lo + ...

    // compare sorted[mid] < key
    movq    (%r14,%rdx,8), %rcx // sorted[mid]
    cmpq    %r11, %rcx
    jge     .Lset_hi            // if sorted[mid] >= key, set hi = mid

    // else lo = mid + 1
    leaq    1(%rdx), %rax
    jmp     .Lbinary

.Lset_hi:
    movq    %rdx, %r9
    jmp     .Lbinary

.Lstore:
    movq    %rax, (%rbx,%r10,8) // idx[t] = lo

    incq    %r10
    jmp     .Lloop_keys

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size lower_bound, .-lower_bound
