# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# Args (SysV AMD64):
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx
#
# For each t in [0,q): idx[t] = smallest i in [0,n] such that
#       i == n or sorted[i] >= keys[t]
# Implemented via classic binary search (lower_bound) per key.

    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Save args into stable registers
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    testq   %rdx, %rdx
    jle     .Ldone          # q <= 0, nothing to do (shouldn't happen per spec, but safe)

    xorq    %r9, %r9        # r9 = t (query index), 0..q-1

.Lquery_loop:
    cmpq    %rdx, %r9
    jge     .Ldone

    movq    (%rcx,%r9,8), %r10   # r10 = key = keys[t]

    xorq    %rax, %rax      # rax = lo = 0
    movq    %rdi, %r11      # r11 = hi = n

.Lbsearch_loop:
    cmpq    %r11, %rax      # while lo < hi
    jge     .Lbsearch_done

    movq    %rax, %r12
    addq    %r11, %r12
    shrq    $1, %r12        # r12 = mid = (lo + hi) / 2

    movq    (%rsi,%r12,8), %r13   # r13 = sorted[mid]

    cmpq    %r10, %r13
    jge     .Lset_hi

    # sorted[mid] < key -> lo = mid + 1
    leaq    1(%r12), %rax
    jmp     .Lbsearch_loop

.Lset_hi:
    # sorted[mid] >= key -> hi = mid
    movq    %r12, %r11
    jmp     .Lbsearch_loop

.Lbsearch_done:
    movq    %rax, (%r8,%r9,8)   # idx[t] = lo

    incq    %r9
    jmp     .Lquery_loop

.Ldone:
    ret

    .size lower_bound, .-lower_bound
