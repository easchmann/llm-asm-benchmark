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
    test    %rdx, %rdx
    jle     .Ldone          # q <= 0 (shouldn't happen per spec, but be safe)

    xor     %r9, %r9        # t = 0 (index into keys/idx)

.Lloop_t:
    cmp     %rdx, %r9
    jge     .Ldone

    mov     %rcx, %r10
    # key = keys[t]
    mov     (%r10,%r9,8), %rax

    xor     %r11, %r11      # lo = 0
    mov     %rdi, %r12      # hi = n

.Lbsearch:
    cmp     %r12, %r11
    jge     .Lstore

    mov     %r11, %r13
    add     %r12, %r13
    sar     $1, %r13        # mid = (lo+hi)/2

    mov     (%rsi,%r13,8), %r14   # sorted[mid]
    cmp     %rax, %r14
    jge     .Lhigh
    # sorted[mid] < key -> lo = mid+1
    lea     1(%r13), %r11
    jmp     .Lbsearch

.Lhigh:
    # sorted[mid] >= key -> hi = mid
    mov     %r13, %r12
    jmp     .Lbsearch

.Lstore:
    mov     %r11, (%r8,%r9,8)
    inc     %r9
    jmp     .Lloop_t

.Ldone:
    ret

    .size lower_bound, .-lower_bound
