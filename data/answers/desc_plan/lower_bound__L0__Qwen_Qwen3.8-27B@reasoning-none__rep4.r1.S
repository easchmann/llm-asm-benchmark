# x86-64 Linux, System V calling convention
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n
# rsi = sorted
# rdx = q
# r8  = keys
# r9  = idx

    .globl lower_bound
    .type  lower_bound, @function

lower_bound:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r13 = sorted
    movq    %rsi, %r13
    # r14 = keys
    movq    %r8,  %r14
    # r15 = idx
    movq    %r9,  %r15
    # rcx = q (outer loop limit)
    movq    %rdx, %rcx
    # r12 = t = 0
    xorq    %r12, %r12

.Louter_start:
    cmpq    %rcx, %r12
    jge     .Lend_outer

    # key = keys[t] -> r11
    movq    (%r14, %r12, 8), %r11
    # lo = 0
    xorq    %rax, %rax
    # hi = n
    movq    %rdi, %rdx

.Linner_loop:
    # while (lo < hi)
    cmpq    %rdx, %rax
    jge     .Linner_done
    # mid = lo + (hi - lo) / 2
    movq    %rdx, %rcx
    subq    %rax, %rcx      # rcx = hi - lo
    shrq    $1, %rcx        # rcx = (hi - lo) / 2
    addq    %rax, %rcx      # rcx = mid
    # sorted[mid] -> r8
    leaq    (%r13, %rcx, 8), %rsi
    movq    (%rsi), %r8
    # if sorted[mid] < key: lo = mid + 1 else hi = mid
    cmpq    %r11, %r8
    jl      .Ltaken         # sorted[mid] < key
    # else: hi = mid
    movq    %rcx, %rdx
    jmp     .Linner_loop
.Ltaken:
    # lo = mid + 1
    leaq    1(%rcx), %rax
    jmp     .Linner_loop

.Linner_done:
    # idx[t] = lo
    movq    %rax, (%r15, %r12, 8)
    incq    %r12
    jmp     .Louter_start

.Lend_outer:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size lower_bound, .-lower_bound
