# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# Arguments (System V AMD64):
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx
#
# For each key, binary search for the first index i in [0,n] such that
# i == n or sorted[i] >= key.

    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Save args to stable registers
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    test    rdx, rdx
    jle     .Ldone          # q <= 0 (shouldn't happen per spec, but be safe)

    xor     r9, r9          # t = 0 (index into keys/idx)

.Lloop_t:
    cmp     r9, rdx
    jge     .Ldone

    mov     r10, rcx
    # key = keys[t]
    mov     rax, [r10 + r9*8]

    xor     r11, r11        # lo = 0
    mov     r12, rdi        # hi = n

.Lbsearch:
    cmp     r11, r12
    jge     .Lstore

    mov     r13, r11
    add     r13, r12
    sar     r13, 1          # mid = (lo+hi)/2

    mov     r14, [rsi + r13*8]   # sorted[mid]
    cmp     r14, rax
    jge     .Lhigh
    # sorted[mid] < key -> lo = mid+1
    lea     r11, [r13 + 1]
    jmp     .Lbsearch

.Lhigh:
    # sorted[mid] >= key -> hi = mid
    mov     r12, r13
    jmp     .Lbsearch

.Lstore:
    mov     [r8 + r9*8], r11
    inc     r9
    jmp     .Lloop_t

.Ldone:
    ret

    .size lower_bound, .-lower_bound
