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
#   idx[t] = smallest i in [0,n] such that i==n or sorted[i] >= keys[t]
# implemented via standard binary search (lower bound).

    .text
    .globl lower_bound
    .type lower_bound,@function

lower_bound:
    # Save args to callee-saved regs we will use across the loop
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    testq   %rdx, %rdx
    jle     .Ldone          # if q <= 0, nothing to do (q >= 1 guaranteed, but be safe)

    xorq    %r9, %r9        # r9 = t (query index), 0..q-1

.Lquery_loop:
    cmpq    %rdx, %r9
    jge     .Ldone

    # load key = keys[t]
    movq    (%rcx,%r9,8), %r10   # r10 = key

    # binary search: lo = 0, hi = n
    xorq    %rax, %rax      # rax = lo
    movq    %rdi, %r11      # r11 = hi = n

.Lbs_loop:
    cmpq    %r11, %rax      # while lo < hi
    jge     .Lbs_done

    # mid = lo + (hi - lo) / 2
    movq    %r11, %r12
    subq    %rax, %r12      # r12 = hi - lo
    sarq    $1, %r12        # r12 = (hi-lo)/2  (unsigned-safe since hi-lo >=0 and small enough)
    addq    %rax, %r12      # r12 = mid

    movq    (%rsi,%r12,8), %r13   # r13 = sorted[mid]

    cmpq    %r10, %r13
    jge     .Lbs_upper       # if sorted[mid] >= key: hi = mid
    # else lo = mid + 1
    leaq    1(%r12), %rax
    jmp     .Lbs_loop

.Lbs_upper:
    movq    %r12, %r11       # hi = mid
    jmp     .Lbs_loop

.Lbs_done:
    # rax = lo = answer
    movq    %rax, (%r8,%r9,8)

    incq    %r9
    jmp     .Lquery_loop

.Ldone:
    ret

    .size lower_bound, .-lower_bound
