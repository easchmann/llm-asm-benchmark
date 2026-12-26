# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
#
# For each key, binary search for the first index i with sorted[i] >= key,
# or n if no such element exists, storing the result in idx.
#
# Per-query registers:
#   rax = lo (inclusive lower bound)
#   r10 = hi (exclusive upper bound)
#   r9  = mid
#   r11 = scratch (loaded value / mid+1)
# Loop-carry registers:
#   rdi = n (constant), rsi = sorted (constant)
#   rcx -> current key, r8 -> current idx slot, rdx = remaining queries

    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    test    %rdx, %rdx          # q == 0? (contract says q >= 1, but be safe)
    je      .Ldone

.Lquery_loop:
    xor     %eax, %eax          # lo = 0
    mov     %rdi, %r10          # hi = n

.Lsearch:
    cmp     %r10, %rax          # lo >= hi ?
    jae     .Lfound

    # mid = lo + (hi - lo) / 2   (overflow-safe)
    mov     %r10, %r9
    sub     %rax, %r9
    shr     $1, %r9
    add     %rax, %r9

    mov     (%rsi,%r9,8), %r11  # v = sorted[mid]
    cmp     (%rcx), %r11        # compare v with key (memory operand)
    lea     1(%r9), %r11        # r11 = mid + 1 (free for use by cmov)
    cmovl   %r11, %rax          # v <  key : lo = mid + 1
    cmovge  %r9, %r10           # v >= key : hi = mid
    jmp     .Lsearch

.Lfound:
    mov     %rax, (%r8)         # *idx = lo
    add     $8, %rcx            # next key
    add     $8, %r8             # next idx slot
    dec     %rdx
    jne     .Lquery_loop

.Ldone:
    ret
    .size   lower_bound, .-lower_bound
