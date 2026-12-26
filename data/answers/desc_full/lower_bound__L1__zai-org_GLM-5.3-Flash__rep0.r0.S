# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For each query t in 0..q-1:
#   idx[t] = smallest i in 0..n with (i == n or sorted[i] >= keys[t])
#
# GNU assembler, AT&T syntax, x86-64 System V ABI.
#
# Register usage (System V):
#   rdi = n
#   rsi = sorted
#   rdx = q            (reused by callee as scratch)
#   rcx = keys
#   r8  = idx
#
# Internal registers:
#   r9  = query loop counter
#   r10 = hi bound of binary search
#   r11 = current key
#   rax = mid index scratch
#   rdx = lo bound of binary search
#
# Only scalar SSE2/integer instructions are used; no function calls.

    .text
    .globl lower_bound
    .type  lower_bound, @function
    .p2align 4
lower_bound:
    movq    %rdx, %r9               # r9 = number of queries remaining
.Lquery_loop:
    testq   %r9, %r9
    jz      .Ldone                  # all queries processed
    decq    %r9

    movq    (%rcx), %r11            # r11 = keys[t] (current query key)
    addq    $8, %rcx                # advance keys pointer

    # Binary search on sorted[0..n-1] for first index with sorted[i] >= key.
    # Invariant: all elements below lo are < key; all elements at/above hi
    # (including virtual position n) are >= key.
    xorl    %edx, %edx              # lo = 0
    movq    %rdi, %r10              # hi = n

.Lsearch_loop:
    cmpq    %r10, %rdx              # while (lo < hi)
    jae     .Lstore                 # lo >= hi -> lo is the answer

    leaq    (%rdx,%r10), %rax       # lo + hi (both < 2^62, no overflow)
    shrq    $1, %rax                # mid = (lo + hi) >> 1, lo <= mid < hi

    cmpq    (%rsi,%rax,8), %r11     # compare key with sorted[mid]:
    jg      .Lgo_right              # key > sorted[mid] -> search right half

    # sorted[mid] >= key: answer is at mid or to its left
    movq    %rax, %r10              # hi = mid
    jmp     .Lsearch_loop

.Lgo_right:
    leaq    1(%rax), %rdx           # lo = mid + 1
    jmp     .Lsearch_loop

.Lstore:
    movq    %rdx, (%r8)             # idx[t] = lo (== n when key exceeds all)
    addq    $8, %r8                 # advance idx pointer
    jmp     .Lquery_loop

.Ldone:
    ret

    .size lower_bound, . - lower_bound
