# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# Args (SysV):
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx
#
# For each t in 0..q-1:
#   idx[t] = smallest i in [0,n] such that i==n or sorted[i] >= keys[t]
# implemented via standard binary search (lower_bound).

    .text
    .globl lower_bound
    .type lower_bound,@function

lower_bound:
    # Save args into stable registers
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    testq   %rdx, %rdx
    jle     .Ldone          # q <= 0 : nothing to do (q>=1 guaranteed but be safe)

    movq    %rdi, %r9       # r9 = n (constant)
    movq    %rsi, %r10      # r10 = sorted base (constant)
    xorq    %r11, %r11      # r11 = t = 0 (loop index)

.Lquery_loop:
    cmpq    %rdx, %r11
    jge     .Ldone

    movq    (%rcx,%r11,8), %rax   # rax = key = keys[t]

    xorq    %rsi, %rsi            # lo = 0
    movq    %r9, %rdi             # hi = n

.Lbsearch_loop:
    cmpq    %rdi, %rsi
    jge     .Lbsearch_done

    movq    %rsi, %r12
    addq    %rdi, %r12
    shrq    $1, %r12              # mid = (lo+hi)/2

    movq    (%r10,%r12,8), %r13   # r13 = sorted[mid]
    cmpq    %rax, %r13
    jl      .Lgo_right            # if sorted[mid] < key: lo = mid+1
    movq    %r12, %rdi            # else: hi = mid
    jmp     .Lbsearch_loop

.Lgo_right:
    leaq    1(%r12), %rsi         # lo = mid+1
    jmp     .Lbsearch_loop

.Lbsearch_done:
    movq    %rsi, (%r8,%r11,8)    # idx[t] = lo

    incq    %r11
    jmp     .Lquery_loop

.Ldone:
    ret

    .size lower_bound, .-lower_bound
