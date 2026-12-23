# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64: n=rdi, sorted=rsi, q=rdx, keys=rcx, idx=r8
# For each key: binary search for the smallest i in 0..n with
# i == n or sorted[i] >= key (first insertion position, lower bound).

    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    testq  %rdx, %rdx          # q == 0? (spec says q >= 1, but be safe)
    jz     .Ldone

.Lkey_loop:
    movq   (%rcx), %r10        # r10 = keys[t]
    xorl   %r11d, %r11d        # lo = 0
    movq   %rdi, %rax          # hi = n
    testq  %rax, %rax
    jz     .Lstore             # defensive: n == 0 -> result 0

.Lsearch:
    cmpq   %rax, %r11          # lo < hi ?
    jge    .Lstore             # no -> lo is the answer
    leaq   (%r11,%rax), %r9    # mid = lo + hi  (no overflow possible)
    shrq   $1, %r9             # mid = (lo + hi) >> 1, logical shift
    cmpq   %r10, (%rsi,%r9,8)  # sorted[mid] vs key (signed)
    jl     .Lless              # sorted[mid] < key: go right
    movq   %r9, %rax           # else hi = mid
    jmp    .Lsearch
.Lless:
    leaq   1(%r9), %r11        # lo = mid + 1
    jmp    .Lsearch

.Lstore:
    movq   %r11, (%r8)         # idx[t] = lo
    addq   $8, %rcx            # advance keys
    addq   $8, %r8             # advance idx
    decq   %rdx                # one fewer key remains
    jnz    .Lkey_loop
.Ldone:
    ret
    .size lower_bound, . - lower_bound
