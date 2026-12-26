# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V AMD64 calling convention:
#   n      -> rdi
#   sorted -> rsi
#   q      -> rdx
#   keys   -> rcx
#   idx    -> r8
#
# For each key t in [0, q): idx[t] = min { i in [0, n] : i == n or sorted[i] >= keys[t] }
#
# Per key: standard binary search with lo=0, hi=n.
# Invariant: all indices < lo have sorted[i] < key, all indices >= hi have sorted[i] >= key.
# Terminates with lo == hi == answer.

    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    # rdx = remaining key count
    testq %rdx, %rdx
    jz    .Ldone

.Lkey_loop:
    movq (%rcx), %r10          # r10 = key
    xorl %r11d, %r11d          # r11 = lo = 0
    movq %rdi, %rax            # rax = hi = n

.Lsearch_loop:
    cmpq %rax, %r11            # lo < hi ?
    jae  .Lstore
    leaq (%r11,%rax), %r9      # mid = lo + hi
    sarq $1, %r9               # mid = (lo + hi) >> 1 (lo+hi < 2n <= nonnegative, no overflow)
                               # signed shift fine: mid >= 0, and mid < 2^63
    cmpq %r10, (%rsi,%r9,8)    # compare sorted[mid] with key (signed)
    jge  .Lhi_mid              # sorted[mid] >= key -> hi = mid
    leaq 1(%r9), %r11          # sorted[mid] < key -> lo = mid + 1
    jmp  .Lsearch_loop
.Lhi_mid:
    movq %r9, %rax             # hi = mid
    jmp  .Lsearch_loop

.Lstore:
    movq %r11, (%r8)           # idx = lo
    addq $8, %rcx
    addq $8, %r8
    decq %rdx
    jnz  .Lkey_loop

.Ldone:
    ret
    .size lower_bound, .-lower_bound
