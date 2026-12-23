    .text
    .globl  lower_bound
    .type   lower_bound, @function
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    test    rdx, rdx
    je      .Ldone

.Lquery_loop:
    mov     rax, [rcx]              # key = keys[t]
    xor     r10d, r10d              # lo = 0
    mov     r11, rdi                # hi = n

.Lbinsearch:
    cmp     r10, r11
    jae     .Lstore                 # while (lo < hi)
    mov     r9, r11
    sub     r9, r10                 # hi - lo
    shr     r9, 1
    add     r9, r10                 # mid = lo + (hi - lo) / 2
    cmp     qword ptr [rsi + r9*8], rax
    jge     .Lhi_update             # sorted[mid] >= key -> hi = mid
    lea     r10, [r9 + 1]           # sorted[mid] < key  -> lo = mid + 1
    jmp     .Lbinsearch

.Lhi_update:
    mov     r11, r9                 # hi = mid
    jmp     .Lbinsearch

.Lstore:
    mov     [r8], r10               # idx[t] = lo
    add     rcx, 8                  # advance keys
    add     r8, 8                   # advance idx
    dec     rdx                     # --q
    jne     .Lquery_loop

.Ldone:
    ret

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
