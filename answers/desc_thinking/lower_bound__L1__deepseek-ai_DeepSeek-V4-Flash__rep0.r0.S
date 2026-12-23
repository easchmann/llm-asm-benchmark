    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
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

    # For each query
    xorl    %r9d, %r9d          # t = 0
.Lloop_queries:
    cmpq    %rdx, %r9
    jge     .Ldone

    # Load key value
    movq    (%rcx,%r9,8), %r10  # key = keys[t]

    # Binary search on sorted[0..n-1]
    xorl    %r11d, %r11d        # lo = 0
    movq    %rdi, %r12          # hi = n
.Lbin_search:
    cmpq    %r12, %r11
    jge     .Lfound

    # mid = lo + (hi - lo) / 2
    movq    %r12, %rax
    subq    %r11, %rax
    shrq    $1, %rax
    addq    %r11, %rax
    movq    %rax, %r13          # mid

    # compare sorted[mid] with key
    movq    (%rsi,%r13,8), %r14
    cmpq    %r10, %r14
    jl      .Lmove_right
    # sorted[mid] >= key => hi = mid
    movq    %r13, %r12
    jmp     .Lbin_search

.Lmove_right:
    # sorted[mid] < key => lo = mid+1
    leaq    1(%r13), %r11
    jmp     .Lbin_search

.Lfound:
    # result = lo (which is r11)
    movq    %r11, (%r8,%r9,8)   # idx[t] = lo

    incq    %r9
    jmp     .Lloop_queries

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size lower_bound, .-lower_bound
