# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64: n=rdi, sorted=rsi, q=rdx, keys=rcx, idx=r8
#
# For each key, binary search for the first index i with sorted[i] >= key,
# or n if none exists. The invariant is:
#   - all elements before lo are < key
#   - all elements at or after hi are >= key
# When sorted[mid] == key we must keep mid in the candidate range (hi = mid),
# so the "go right" branch must trigger only when key > sorted[mid] (jg),
# not when key >= sorted[mid] (jge).

    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    # rdx = number of remaining keys
    # rcx walks keys, r8 walks idx
.Lkey_loop:
    test %rdx, %rdx
    jz   .Ldone

    mov  (%rcx), %r10        # r10 = key
    xor  %r11, %r11          # lo = 0
    mov  %rdi, %rax          # hi = n

.Lsearch:
    cmp  %rax, %r11
    jae  .Lstore             # while (lo < hi)
    mov  %r11, %r9
    add  %rax, %r9           # lo + hi (cannot overflow: both < 2^63)
    shr  $1, %r9             # mid = (lo + hi) >> 1
    cmp  (%rsi,%r9,8), %r10  # flags = key - sorted[mid] (signed)
    jg   .Lgt                # if key > sorted[mid] -> lo = mid + 1
    mov  %r9, %rax           # else (key <= sorted[mid]) -> hi = mid
    jmp  .Lsearch
.Lgt:
    lea  1(%r9), %r11        # lo = mid + 1
    jmp  .Lsearch

.Lstore:
    mov  %r11, (%r8)         # idx = lo
    add  $8, %rcx
    add  $8, %r8
    dec  %rdx
    jmp  .Lkey_loop

.Ldone:
    ret
    .size lower_bound, .-lower_bound
