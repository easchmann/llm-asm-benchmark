# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For each t in [0, q):
#   idx[t] = min { i in [0, n] : i == n or sorted[i] >= keys[t] }
# i.e. the standard lower bound (binary search) index.
#
# GNU assembler, AT&T syntax, x86-64 System V.
#
# Register usage (System V):
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx
#
# Internal:
#   r9  = n (kept for the whole call)
#   r10 = current key
#   rax = lo
#   r11 = hi
#   rdi = mid (scratch)

    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    mov    %rdi, %r9            # r9 = n (saved; rdi is reused as scratch)
    test   %rdx, %rdx
    jz     .Ldone

.Louter:
    mov    (%rcx), %r10         # r10 = keys[t]
    add    $8, %rcx
    xor    %eax, %eax           # lo = 0
    mov    %r9, %r11            # hi = n

.Lsearch:
    cmp    %r11, %rax
    jae    .Lstore              # lo >= hi  ->  found
    lea    (%rax,%r11), %rdi    # mid = lo + hi
    shr    $1, %rdi             # mid = (lo + hi) / 2
    mov    %rdi, %rax           # tentative result: hi = mid
    cmp    (%rsi,%rdi,8), %r10  # compare key with sorted[mid]
    jge    .Lsearch             # key >= sorted[mid] -> hi = mid (keep rax = mid)
    lea    1(%rdi), %rax        # sorted[mid] > key -> lo = mid + 1
    jmp    .Lsearch

.Lstore:
    mov    %rax, (%r8)          # idx[t] = lo
    add    $8, %r8
    dec    %rdx
    jnz    .Louter

.Ldone:
    ret

    .size lower_bound, . - lower_bound
    .section .note.GNU-stack,"",@progbits
