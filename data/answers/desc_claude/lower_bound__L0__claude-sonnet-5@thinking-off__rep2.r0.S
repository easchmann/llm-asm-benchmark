# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# System V AMD64 calling convention. No external calls made.

    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Save arguments into stable registers
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    testq   %rdx, %rdx
    jle     .Ldone          # if q <= 0, nothing to do (q >= 1 guaranteed, but be safe)

    xorq    %r9, %r9        # r9 = t = 0

.Lloop_t:
    cmpq    %rdx, %r9
    jge     .Ldone

    movq    (%rcx,%r9,8), %r10   # r10 = key = keys[t]

    xorq    %rax, %rax      # rax = lo = 0
    movq    %rdi, %r11      # r11 = hi = n

.Lbsearch:
    cmpq    %r11, %rax      # while (lo < hi)
    jge     .Lstore

    movq    %r11, %r12
    subq    %rax, %r12      # r12 = hi - lo
    sarq    $1, %r12        # r12 = (hi - lo) / 2
    addq    %rax, %r12      # r12 = mid = lo + (hi-lo)/2

    movq    (%rsi,%r12,8), %r13   # r13 = sorted[mid]
    cmpq    %r10, %r13
    jl      .Llower
    # sorted[mid] >= key -> hi = mid
    movq    %r12, %r11
    jmp     .Lbsearch

.Llower:
    # sorted[mid] < key -> lo = mid + 1
    leaq    1(%r12), %rax
    jmp     .Lbsearch

.Lstore:
    movq    %rax, (%r8,%r9,8)   # idx[t] = lo

    incq    %r9
    jmp     .Lloop_t

.Ldone:
    ret

    .size lower_bound, . - lower_bound
