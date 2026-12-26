# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# Arguments (System V AMD64):
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx
#
# For each key in keys[0..q-1], perform a binary search in sorted[0..n-1]
# to find the first index i such that sorted[i] >= key, or n if none.
# Store the result into idx[0..q-1].

.globl lower_bound
.type lower_bound,@function

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    testq   %rdx, %rdx
    jle     .Ldone

    pushq   %r12
    pushq   %r13

    xorq    %r9, %r9          # r9 = key index j = 0

.Lkey_loop:
    movq    (%rcx,%r9,8), %rax   # rax = key = keys[j]

    xorq    %r10, %r10        # lo = 0
    movq    %rdi, %r11        # hi = n

.Lbsearch:
    cmpq    %r11, %r10        # while lo < hi
    jge     .Lbsearch_done

    movq    %r10, %r12
    addq    %r11, %r12
    shrq    $1, %r12          # mid = (lo+hi)/2

    movq    (%rsi,%r12,8), %r13   # sorted[mid]
    cmpq    %rax, %r13
    jl      .Lgo_right

    # sorted[mid] >= key  -> hi = mid
    movq    %r12, %r11
    jmp     .Lbsearch

.Lgo_right:
    # sorted[mid] < key -> lo = mid + 1
    leaq    1(%r12), %r10
    jmp     .Lbsearch

.Lbsearch_done:
    movq    %r10, (%r8,%r9,8)   # idx[j] = lo

    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lkey_loop

    popq    %r13
    popq    %r12

.Ldone:
    ret

.size lower_bound, .-lower_bound
