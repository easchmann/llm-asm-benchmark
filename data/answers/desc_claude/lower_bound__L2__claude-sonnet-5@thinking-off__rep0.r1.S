# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# Arguments (System V AMD64):
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx
#
# For each t in [0,q): idx[t] = first index i in [0,n] such that
# i==n or sorted[i] >= keys[t]. Implemented via binary search per key.

    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    pushq   %r12
    pushq   %r13

    testq   %rdx, %rdx
    jle     .Ldone

    xorq    %r9, %r9        # t = 0

.Lloop_t:
    movq    (%rcx,%r9,8), %rax   # key = keys[t]
    xorq    %r10, %r10           # lo = 0
    movq    %rdi, %r11           # hi = n

.Lbsearch:
    cmpq    %r11, %r10
    jge     .Lbsearch_done
    # mid = lo + (hi - lo) / 2
    movq    %r11, %r12
    subq    %r10, %r12
    shrq    $1, %r12
    addq    %r10, %r12           # mid = lo + (hi-lo)/2

    movq    (%rsi,%r12,8), %r13  # sorted[mid]
    cmpq    %rax, %r13
    jge     .Lgo_left
    # sorted[mid] < key -> lo = mid+1
    leaq    1(%r12), %r10
    jmp     .Lbsearch

.Lgo_left:
    # sorted[mid] >= key -> hi = mid
    movq    %r12, %r11
    jmp     .Lbsearch

.Lbsearch_done:
    movq    %r10, (%r8,%r9,8)    # idx[t] = lo

    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lloop_t

.Ldone:
    popq    %r13
    popq    %r12
    ret

    .size lower_bound, .-lower_bound
