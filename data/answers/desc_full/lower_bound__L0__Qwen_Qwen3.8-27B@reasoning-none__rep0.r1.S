    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Arguments (System V AMD64 ABI):
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    # Save callee-saved registers we'll use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    # r14 = n (copy of rdi)
    # r15 = q (copy of rdx)
    movq    %rdi, %r14
    movq    %rdx, %r15

    # r12 = sorted (rsi)
    # r13 = keys (rcx)
    # r11 = idx (r8)
    movq    %rsi, %r12
    movq    %rcx, %r13
    movq    %r8,  %r11

    # t = 0
    xorq    %rbx, %rbx   # rbx = t

.Louter:
    cmpq    %rbx, %r15
    jge     .Ldone

    # lo = 0, hi = n
    xorq    %r10, %r10   # r10 = lo
    movq    %r14, %r9    # r9 = hi

    # Load key
    movq    (%r13, %rbx, 8), %rax  # rax = keys[t]

.Linner:
    # while (lo < hi)
    cmpq    %r10, %r9
    jge     .Lstore_idx

    # mid = lo + (hi - lo) / 2
    movq    %r9, %rcx        # rcx = hi
    subq    %r10, %rcx       # rcx = hi - lo
    shrq    $1, %rcx         # rcx = (hi - lo) / 2
    addq    %r10, %rcx       # rcx = lo + (hi - lo)/2 = mid

    # sorted[mid]
    movq    (%r12, %rcx, 8), %rdx

    # if sorted[mid] < keys[t] -> lo = mid + 1; else hi = mid
    cmpq    %rax, %rdx
    jl      .Lgo_lo

    # hi = mid
    movq    %rcx, %r9
    jmp     .Linner

.Lgo_lo:
    # lo = mid + 1
    addq    $1, %rcx
    movq    %rcx, %r10
    jmp     .Linner

.Lstore_idx:
    # idx[t] = lo
    movq    %r10, (%r11, %rbx, 8)
    incq    %rbx
    jmp     .Louter

.Ldone:
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size lower_bound, .-lower_bound
