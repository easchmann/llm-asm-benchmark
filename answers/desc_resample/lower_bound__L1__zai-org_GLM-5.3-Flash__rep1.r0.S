    .section .text
    .globl  lower_bound
    .type   lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
# Uses only caller-saved registers and argument registers; no stack frame needed.
#
# Register allocation:
#   r10 - n (constant across all queries)
#   rsi - pointer into sorted (base, never advanced)
#   rcx - pointer to current key (advanced by 8 per query)
#   rdx - remaining query count
#   r8  - pointer to current output slot (advanced by 8 per query)
#   r11 - current key value
#   rax - binary search lower bound (lo)
#   rdi - binary search upper bound (hi)
#   r9  - midpoint scratch
lower_bound:
    mov     r10, rdi                # r10 = n

.Lnext_query:
    test    rdx, rdx                # any queries left?
    jz      .Ldone
    dec     rdx                     # consume one query

    mov     r11, [rcx]              # r11 = keys[t]
    add     rcx, 8

    xor     eax, eax                # lo = 0
    mov     rdi, r10                # hi = n

.Lsearch:
    cmp     rax, rdi                # lo >= hi ?
    jae     .Lfound

    lea     r9, [rax + rdi]         # r9 = lo + hi
    sar     r9, 1                   # r9 = mid = (lo + hi) / 2

    cmp     [rsi + r9*8], r11       # sorted[mid] vs key
    jge     .Lgo_left               # sorted[mid] >= key -> hi = mid
    lea     rax, [r9 + 1]           # sorted[mid] < key  -> lo = mid + 1
    jmp     .Lsearch

.Lgo_left:
    mov     rdi, r9                 # hi = mid
    jmp     .Lsearch

.Lfound:
    mov     [r8], rax               # idx[t] = lo
    add     r8, 8
    jmp     .Lnext_query

.Ldone:
    ret

    .size   lower_bound, .-lower_bound
