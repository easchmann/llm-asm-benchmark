# x86-64 Linux, System V calling convention
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n
# rsi = sorted
# rdx = q
# rcx = keys
# r8  = idx

    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r12 = n
    movq    %rdi, %r12
    # r13 = sorted
    movq    %rsi, %r13
    # r14 = q
    movq    %rdx, %r14
    # r15 = keys
    movq    %rcx, %r15
    # rdi = idx
    # Keep idx in rdi

    # t = 0
    xorq    %rax, %rax   # rax = t

.Louter:
    # Check t < q
    cmpq    %r14, %rax
    jge     .Ldone

    # lo = 0
    xorq    %rcx, %rcx   # rcx = lo
    # hi = n
    movq    %r12, %rdx   # rdx = hi

.Linner:
    # lo < hi?
    cmpq    %rdx, %rcx
    jge     .Linner_done

    # mid = lo + (hi - lo) / 2
    # mid = (lo + hi) / 2  (since lo < hi, and both non-negative, this is safe)
    # But to be safe: mid = lo + (hi - lo) / 2
    movq    %rdx, %r8
    subq    %rcx, %r8
    shrq    $1, %r8
    addq    %rcx, %r8    # r8 = mid

    # load sorted[mid]
    movq    (%r13, %r8, 8), %r9

    # load keys[t]
    movq    (%r15, %rax, 8), %r10

    # if sorted[mid] < keys[t]
    cmpq    %r10, %r9
    jge     .Lhi_path    # if sorted[mid] >= keys[t], go to hi = mid

    # lo = mid + 1
    addq    $1, %r8
    movq    %r8, %rcx
    jmp     .Linner

.Lhi_path:
    # hi = mid
    movq    %r8, %rdx
    jmp     .Linner

.Linner_done:
    # idx[t] = lo
    movq    %rcx, (%rdi, %rax, 8)

    # t++
    incq    %rax
    jmp     .Louter

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size lower_bound, .-lower_bound
