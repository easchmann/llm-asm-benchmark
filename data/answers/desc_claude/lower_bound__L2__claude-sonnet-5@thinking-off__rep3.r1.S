# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# Args (SysV):
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx
#
# For each key, perform a binary search over sorted[0..n) to find
# the smallest index i such that sorted[i] >= key, or n if none.

    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    pushq   %r12
    pushq   %r13
    pushq   %r14

    testq   %rdx, %rdx
    jle     .Ldone          # q <= 0, nothing to do (shouldn't happen per spec but be safe)

    xorq    %r9, %r9        # r9 = t (loop index over keys)

.Lloop_t:
    cmpq    %rdx, %r9
    jge     .Ldone

    movq    (%rcx,%r9,8), %r11   # r11 = key = keys[t]

    xorq    %rax, %rax      # rax = lo = 0
    movq    %rdi, %r10      # r10 = hi = n

.Lbsearch:
    cmpq    %r10, %rax      # lo < hi ?
    jge     .Lbsearch_done

    movq    %rax, %r12      # r12 = lo
    movq    %r10, %r13      # r13 = hi
    subq    %r12, %r13      # r13 = hi - lo
    sarq    $1, %r13        # r13 = (hi - lo) / 2
    addq    %r12, %r13      # r13 = mid = lo + (hi-lo)/2

    movq    (%rsi,%r13,8), %r14  # r14 = sorted[mid]
    cmpq    %r11, %r14
    jge     .Lmove_hi

    # sorted[mid] < key -> lo = mid + 1
    leaq    1(%r13), %rax
    jmp     .Lbsearch

.Lmove_hi:
    # sorted[mid] >= key -> hi = mid
    movq    %r13, %r10
    jmp     .Lbsearch

.Lbsearch_done:
    movq    %rax, (%r8,%r9,8)   # idx[t] = lo

    incq    %r9
    jmp     .Lloop_t

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size lower_bound, .-lower_bound
