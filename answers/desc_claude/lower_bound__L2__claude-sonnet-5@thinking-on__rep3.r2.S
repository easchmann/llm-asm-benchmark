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
    push    %r12
    push    %r13

    test    %rdx, %rdx
    jle     .Ldone

    xor     %r9, %r9          # t = 0

.Louter:
    mov     (%rcx, %r9, 8), %rax   # key = keys[t]
    xor     %r10, %r10            # lo = 0
    mov     %rdi, %r11            # hi = n

.Lbsearch:
    cmp     %r11, %r10
    jge     .Lstore

    mov     %r10, %r12
    add     %r11, %r12
    sar     $1, %r12              # mid = (lo + hi) / 2  (lo,hi >= 0)

    mov     (%rsi, %r12, 8), %r13  # sorted[mid]
    cmp     %rax, %r13
    jl      .Lless

    mov     %r12, %r11            # hi = mid
    jmp     .Lbsearch

.Lless:
    lea     1(%r12), %r10          # lo = mid + 1
    jmp     .Lbsearch

.Lstore:
    mov     %r10, (%r8, %r9, 8)    # idx[t] = lo

    inc     %r9
    cmp     %rdx, %r9
    jl      .Louter

.Ldone:
    pop     %r13
    pop     %r12
    ret

    .size lower_bound, .-lower_bound
