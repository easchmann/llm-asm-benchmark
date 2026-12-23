    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Function signature:
    #   void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
    #   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

    test    rdx, rdx
    jle     .Ldone              # if q <= 0, nothing to do

    xor     r9, r9              # t = 0 (loop counter)

.Lloop:
    # Binary search on sorted[0..n) for keys[t]
    mov     r10, 0              # lo = 0
    mov     r11, rdi            # hi = n

.Lsearch:
    cmp     r10, r11
    jge     .Lstore            # while (lo < hi)

    # mid = lo + (hi - lo) / 2
    mov     r12, r11
    sub     r12, r10            # hi - lo
    shr     r12, 1              # (hi - lo) / 2
    add     r12, r10            # mid

    # Compare sorted[mid] < keys[t]
    mov     r13, qword ptr [rsi + r12*8]   # sorted[mid]
    mov     r14, qword ptr [rcx + r9*8]    # keys[t]
    cmp     r13, r14
    jge     .Ltake_hi           # if sorted[mid] >= keys[t], take hi branch

    # sorted[mid] < keys[t] => lo = mid + 1
    lea     r10, [r12 + 1]
    jmp     .Lsearch

.Ltake_hi:
    # else => hi = mid
    mov     r11, r12
    jmp     .Lsearch

.Lstore:
    # idx[t] = lo
    mov     qword ptr [r8 + r9*8], r10

    # next t
    inc     r9
    cmp     r9, rdx
    jl      .Lloop

.Ldone:
    ret
    .size lower_bound, .-lower_bound
