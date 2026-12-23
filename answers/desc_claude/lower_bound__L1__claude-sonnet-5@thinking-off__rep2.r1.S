# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# rdi = n
# rsi = sorted
# rdx = q
# rcx = keys
# r8  = idx
#
# For each t in [0,q): binary search smallest i in [0,n] such that
# i == n or sorted[i] >= keys[t].

    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Save args into stable registers
    movq    %rdi, %r9      # n
    movq    %rsi, %r10     # sorted
    movq    %rdx, %r11     # q
    movq    %rcx, %r12     # keys
    movq    %r8,  %r13     # idx

    testq   %r11, %r11
    jle     .Ldone

    xorq    %r14, %r14     # t = 0

.Lquery_loop:
    cmpq    %r11, %r14
    jge     .Ldone

    movq    (%r12,%r14,8), %rax   # key = keys[t]

    xorq    %rbx, %rbx            # lo = 0
    movq    %r9, %rcx             # hi = n

.Lbsearch_loop:
    cmpq    %rcx, %rbx
    jge     .Lbsearch_done

    movq    %rbx, %rdx
    addq    %rcx, %rdx
    shrq    $1, %rdx               # mid = (lo+hi)/2

    movq    (%r10,%rdx,8), %rsi    # sorted[mid]
    cmpq    %rax, %rsi
    jl      .Lgo_right

    movq    %rdx, %rcx             # hi = mid
    jmp     .Lbsearch_loop

.Lgo_right:
    leaq    1(%rdx), %rbx          # lo = mid + 1
    jmp     .Lbsearch_loop

.Lbsearch_done:
    movq    %rbx, (%r13,%r14,8)    # idx[t] = lo

    incq    %r14
    jmp     .Lquery_loop

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size lower_bound, .-lower_bound
