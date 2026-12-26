    .file   "lower_bound.s"
    .globl  lower_bound
    .type   lower_bound, @function

lower_bound:
    # Arguments (System V AMD64):
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12     # r12 = n
    movq    %rsi, %r13     # r13 = sorted
    movq    %rdx, %r14     # r14 = q
    movq    %rcx, %r15     # r15 = keys
    movq    %r8, %rbx      # rbx = idx

    # Loop over each key
    testq   %r14, %r14
    jz      .Ldone

.Lkey_loop:
    # Load key and save it
    movq    (%r15), %rax   # rax = key
    lea     8(%r15), %r15  # advance keys pointer

    # Binary search: find first index in sorted[0..n) with sorted[idx] >= key
    # lo = 0, hi = n
    xorq    %rcx, %rcx     # lo = 0
    movq    %r12, %rdi     # hi = n

.Lsearch_loop:
    cmpq    %rcx, %rdi
    jge     .Lstore_idx    # if lo >= hi, done

    # mid = lo + (hi - lo) / 2
    movq    %rdi, %r8      # r8 = hi
    subq    %rcx, %r8      # r8 = hi - lo
    shrq    $1, %r8        # r8 = (hi - lo) / 2
    addq    %rcx, %r8      # r8 = mid

    # Load sorted[mid]
    lea     (%r13, %r8, 8), %rsi
    movq    (%rsi), %rsi

    # Compare sorted[mid] with key: if sorted[mid] < key, lo = mid + 1; else hi = mid
    cmpq    %rax, %rsi
    jl      .Lgo_left
    # sorted[mid] >= key, so hi = mid
    movq    %r8, %rdi
    jmp     .Lsearch_loop

.Lgo_left:
    # sorted[mid] < key, so lo = mid + 1
    addq    $1, %r8
    movq    %r8, %rcx
    jmp     .Lsearch_loop

.Lstore_idx:
    # %rcx is the answer
    movq    %rcx, 0(%rbx)
    lea     8(%rbx), %rbx  # advance idx pointer
    decq    %r14
    jnz     .Lkey_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   lower_bound, .-lower_bound
