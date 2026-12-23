    .text
    .globl lower_bound
    .type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
# r10 = key, r11 = lo, rax = hi, r9 = mid

lower_bound:
    test    %rdx, %rdx
    jle     .Ldone                  # nothing to do if q <= 0

.Lkey_loop:
    mov     (%rcx), %r10            # r10 = key
    xor     %r11d, %r11d            # lo = 0
    mov     %rdi, %rax              # hi = n

.Lsearch_loop:
    cmp     %rax, %r11              # lo vs hi
    jge     .Lsearch_done           # while (lo < hi)
    lea     (%r11,%rax), %r9        # r9 = lo + hi
    shr     $1, %r9                 # mid = (lo + hi) >> 1
    cmp     %r10, (%rsi,%r9,8)      # sorted[mid] - key (signed)
    jl      .Lgo_right              # if (sorted[mid] < key)
    mov     %r9, %rax               # hi = mid
    jmp     .Lsearch_loop
.Lgo_right:
    lea     1(%r9), %r11            # lo = mid + 1
    jmp     .Lsearch_loop

.Lsearch_done:
    mov     %r11, (%r8)             # *idx = lo
    add     $8, %rcx                # keys++
    add     $8, %r8                 # idx++
    dec     %rdx
    jne     .Lkey_loop

.Ldone:
    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
