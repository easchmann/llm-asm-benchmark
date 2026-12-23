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
    pushq   %r12
    pushq   %r13

    testq   %rdx, %rdx
    jle     .Ldone

    xorq    %r9, %r9        # r9 = t (query index), 0..q-1

.Lquery_loop:
    cmpq    %rdx, %r9
    jge     .Ldone

    movq    (%rcx,%r9,8), %r10   # r10 = key = keys[t]

    xorq    %rax, %rax      # rax = lo
    movq    %rdi, %r11      # r11 = hi = n

.Lbs_loop:
    cmpq    %r11, %rax      # while lo < hi
    jge     .Lbs_done

    movq    %r11, %r12
    subq    %rax, %r12      # r12 = hi - lo
    sarq    $1, %r12        # r12 = (hi-lo)/2
    addq    %rax, %r12      # r12 = mid

    movq    (%rsi,%r12,8), %r13   # r13 = sorted[mid]

    cmpq    %r10, %r13
    jge     .Lbs_upper
    leaq    1(%r12), %rax
    jmp     .Lbs_loop

.Lbs_upper:
    movq    %r12, %r11
    jmp     .Lbs_loop

.Lbs_done:
    movq    %rax, (%r8,%r9,8)

    incq    %r9
    jmp     .Lquery_loop

.Ldone:
    popq    %r13
    popq    %r12
    ret

    .size lower_bound, .-lower_bound
