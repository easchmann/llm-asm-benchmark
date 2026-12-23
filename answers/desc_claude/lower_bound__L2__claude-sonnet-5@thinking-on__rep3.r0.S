    .text
    .globl lower_bound
    .type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n
# rsi = sorted
# rdx = q
# rcx = keys
# r8  = idx

lower_bound:
    test    rdx, rdx
    jle     .Ldone

    xor     r9, r9          # t = 0

.Louter:
    mov     rax, [rcx + r9*8]   # key = keys[t]
    xor     r10, r10            # lo = 0
    mov     r11, rdi            # hi = n

.Lbsearch:
    cmp     r10, r11
    jge     .Lstore

    mov     r12, r10
    add     r12, r11
    sar     r12, 1              # mid = (lo + hi) / 2  (lo,hi >= 0)

    mov     r13, [rsi + r12*8]  # sorted[mid]
    cmp     r13, rax
    jl      .Lless

    mov     r11, r12            # hi = mid
    jmp     .Lbsearch

.Lless:
    lea     r10, [r12 + 1]      # lo = mid + 1
    jmp     .Lbsearch

.Lstore:
    mov     [r8 + r9*8], r10    # idx[t] = lo

    inc     r9
    cmp     r9, rdx
    jl      .Louter

.Ldone:
    ret

    .size lower_bound, .-lower_bound
