    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    movq    %rdx, %r15        # r15 = q
    xorq    %r12, %r12        # r12 = t (loop counter)

.Lloop_t:
    cmpq    %r15, %r12
    jge     .Ldone

    # Load keys[t]
    movq    (%rcx,%r12,8), %r13   # r13 = keys[t]

    movq    %rdi, %rax             # rax = n
    xorl    %ebx, %ebx             # rbx = lo = 0
    movq    %rdi, %r14             # r14 = hi = n

.Lwhile_loop:
    cmpq    %r14, %rbx
    jge     .Lstore_idx

    movq    %r14, %rax
    subq    %rbx, %rax             # rax = hi - lo
    shrq    $1, %rax
    addq    %rbx, %rax             # rax = lo + (hi-lo)/2 = mid

    # Check sorted[mid] < keys[t]
    movq    (%rsi,%rax,8), %rdx
    cmpq    %r13, %rdx
    jge     .Lset_hi

    # sorted[mid] < keys[t] → lo = mid + 1
    leaq    1(%rax), %rbx
    jmp     .Lwhile_loop

.Lset_hi:
    movq    %rax, %r14             # hi = mid
    jmp     .Lwhile_loop

.Lstore_idx:
    movq    %rbx, (%r8,%r12,8)     # idx[t] = lo
    incq    %r12                   # t++
    jmp     .Lloop_t

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size lower_bound, .-lower_bound
