# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# Args (System V AMD64):
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx
#
# For each t in 0..q-1:
#   idx[t] = smallest i in 0..n such that i == n or sorted[i] >= keys[t]
# implemented with a standard binary search per query.

    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Save callee-used registers we need across the loop
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n       (keep)
    # rsi = sorted  (keep)
    # rdx = q       -> move to r12
    # rcx = keys    -> move to r13
    # r8  = idx     -> move to r14

    movq    %rdx, %r12      # r12 = q
    movq    %rcx, %r13      # r13 = keys
    movq    %r8,  %r14      # r14 = idx

    testq   %r12, %r12
    jle     .Ldone

    xorq    %r15, %r15      # r15 = t = 0

.Lquery_loop:
    cmpq    %r12, %r15
    jge     .Ldone

    movq    (%r13,%r15,8), %r9   # r9 = key = keys[t]

    xorq    %rax, %rax           # lo = 0
    movq    %rdi, %r10           # hi = n

.Lbsearch:
    cmpq    %r10, %rax           # while lo < hi
    jge     .Lbsearch_done

    movq    %rax, %r11
    addq    %r10, %r11
    shrq    $1, %r11             # mid = (lo + hi) / 2  (no overflow concern: indices are array sizes)

    cmpq    %r9, (%rsi,%r11,8)   # compare sorted[mid] vs key
    jl      .Lgo_right

    # sorted[mid] >= key -> hi = mid
    movq    %r11, %r10
    jmp     .Lbsearch

.Lgo_right:
    # sorted[mid] < key -> lo = mid + 1
    leaq    1(%r11), %rax
    jmp     .Lbsearch

.Lbsearch_done:
    movq    %rax, (%r14,%r15,8)  # idx[t] = lo

    incq    %r15
    jmp     .Lquery_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size lower_bound, .-lower_bound
