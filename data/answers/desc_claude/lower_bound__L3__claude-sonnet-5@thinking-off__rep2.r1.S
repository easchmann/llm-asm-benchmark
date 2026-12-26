# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# For each key[i], find the first position p in sorted (0 <= p <= n) such that
# sorted[p] >= key[i], using binary search.

.globl lower_bound
.text
.type lower_bound,@function

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    testq   %rdx, %rdx
    jle     .Ldone

    pushq   %r12
    pushq   %r13

    xorq    %r9, %r9            # r9 = loop index over keys, i = 0

.Lkey_loop:
    cmpq    %rdx, %r9
    jge     .Lcleanup

    movq    (%rcx,%r9,8), %r10  # r10 = key[i]

    xorq    %rax, %rax          # lo = 0
    movq    %rdi, %r11          # hi = n

.Lbsearch:
    cmpq    %r11, %rax          # while (lo < hi)
    jge     .Lbsearch_done

    movq    %rax, %r12
    addq    %r11, %r12
    sarq    $1, %r12            # mid = (lo + hi) / 2

    movq    (%rsi,%r12,8), %r13 # sorted[mid]
    cmpq    %r10, %r13          # compare sorted[mid] vs key
    jl      .Llo_update
    # sorted[mid] >= key -> hi = mid
    movq    %r12, %r11
    jmp     .Lbsearch

.Llo_update:
    # sorted[mid] < key -> lo = mid + 1
    leaq    1(%r12), %rax
    jmp     .Lbsearch

.Lbsearch_done:
    movq    %rax, (%r8,%r9,8)   # idx[i] = lo

    incq    %r9
    jmp     .Lkey_loop

.Lcleanup:
    popq    %r13
    popq    %r12

.Ldone:
    ret

.size lower_bound,.-lower_bound
