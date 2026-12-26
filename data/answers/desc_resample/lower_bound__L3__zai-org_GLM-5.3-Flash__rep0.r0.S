# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# For each key, store the index of the first element of sorted >= key (or n).
#
# System V AMD64 ABI, GNU/AT&T syntax.
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx

    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .p2align 4
lower_bound:
    push    %r12
    push    %r13

    mov     %rdi, %r12          # r12 = n (upper bound for every search)

.Louter_loop:
    mov     (%rcx), %r9         # r9 = key = *keys
    add     $8, %rcx            # advance keys pointer

    xor     %r10d, %r10d        # r10 = lo = 0
    mov     %r12, %r11          # r11 = hi = n

    # Branchless binary search:
    #   while (lo < hi) {
    #     mid = (lo + hi) / 2;
    #     if (sorted[mid] < key) lo = mid + 1; else hi = mid;
    #   }
    # Since lo < hi whenever the loop body runs, (lo + hi) cannot overflow
    # and lo <= mid < hi, so the interval always shrinks.
.Linner_loop:
    mov     %r10, %rax
    add     %r11, %rax
    shr     $1, %rax            # rax = mid = (lo + hi) >> 1

    lea     1(%rax), %r13       # r13 = mid + 1

    cmp     %r9, (%rsi,%rax,8)  # flags from sorted[mid] - key
    cmovl   %r13, %r10          # sorted[mid] < key  -> lo = mid + 1
    cmovge  %rax, %r11          # sorted[mid] >= key -> hi = mid

    cmp     %r11, %r10          # lo - hi
    jl      .Linner_loop        # continue while lo < hi

    mov     %r10, (%r8)         # *idx = lo (answer for this key)
    add     $8, %r8             # advance idx pointer

    dec     %rdx
    jnz     .Louter_loop        # repeat for all q keys

    pop     %r13
    pop     %r12
    ret
    .size   lower_bound, . - lower_bound
