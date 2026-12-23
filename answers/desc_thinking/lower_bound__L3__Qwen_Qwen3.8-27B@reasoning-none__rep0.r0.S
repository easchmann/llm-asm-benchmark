    .file   "lower_bound.S"
    .globl  lower_bound
    .type   lower_bound, @function

lower_bound:
    # System V AMD64 ABI:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = sorted
    movq    %rdx, %r14      # r14 = q
    movq    %rcx, %r15      # r15 = keys
    movq    %r8,  %rbx      # rbx = idx

    # Outer loop: for each key index i from 0 to q-1
    movq    $0, %r11        # r11 = key index

.Lkey_loop:
    cmpq    %r14, %r11
    jge     .Ldone

    # Load key into r10
    movq    (%r15, %r11, 8), %r10    # r10 = keys[i]

    # Binary search: find first position in sorted[0..n) where sorted[pos] >= key
    # lo = 0, hi = n
    movq    $0, %rcx        # rcx = lo
    movq    %r12, %rdx      # rdx = hi = n

.Lbin_search:
    cmpq    %rdx, %rcx
    je      .Lbin_done      # lo == hi, answer = lo

    # mid = lo + (hi - lo) / 2
    subq    %rcx, %rdx      # rdx = hi - lo
    sarq    $1, %rdx        # rdx = (hi - lo) / 2
    addq    %rdx, %rcx      # rcx = mid

    # Load sorted[mid]
    movq    (%r13, %rcx, 8), %rax   # rax = sorted[mid]

    # Compare sorted[mid] with key (r10)
    # If sorted[mid] < key: lo = mid + 1
    # Else: hi = mid
    cmpq    %r10, %rax
    jl      .Lgo_right       # sorted[mid] < key

    # sorted[mid] >= key: hi = mid
    movq    %rcx, %rdx      # hi = mid
    jmp     .Lbin_search

.Lgo_right:
    # sorted[mid] < key: lo = mid + 1
    addq    $1, %rcx        # lo = mid + 1
    jmp     .Lbin_search

.Lbin_done:
    # Answer is in rcx
    movq    %rcx, (%rbx, %r11, 8)  # idx[i] = rcx

    addq    $1, %r11
    jmp     .Lkey_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   lower_bound, .-lower_bound
