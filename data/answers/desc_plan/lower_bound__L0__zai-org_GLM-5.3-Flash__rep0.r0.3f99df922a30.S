# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
# Branchless scalar binary search per query using cmov.

    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    push    %rbx
    mov     %rdi, %rbx          # rbx = n (callee-saved, preserved across queries)

.Lquery_loop:
    xor     %r9d, %r9d          # lo = 0
    mov     %rbx, %r10          # hi = n

.Lsearch_loop:
    mov     %r10, %r11
    sub     %r9, %r11           # r11 = hi - lo (>= 0)
    shr     $1, %r11            # r11 = (hi - lo) / 2
    add     %r9, %r11           # mid = lo + (hi - lo)/2,  lo <= mid < hi
    mov     (%rsi,%r11,8), %rax # rax = sorted[mid]
    cmp     (%rcx), %rax        # signed compare sorted[mid] vs keys[t]
    lea     1(%r11), %rax       # rax = mid + 1
    cmovl   %rax, %r9           # if sorted[mid] < key: lo = mid + 1
    cmovge  %r11, %r10          # if sorted[mid] >= key: hi = mid
    cmp     %r10, %r9
    jne     .Lsearch_loop       # while (lo < hi) -- lo <= hi always after update

    mov     %r9, (%r8)          # idx[t] = lo
    add     $8, %rcx            # next key
    add     $8, %r8             # next output slot
    dec     %rdx
    jnz     .Lquery_loop

    pop     %rbx
    ret
    .size lower_bound, .-lower_bound
