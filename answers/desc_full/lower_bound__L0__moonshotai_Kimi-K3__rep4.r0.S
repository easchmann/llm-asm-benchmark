    .text
    .p2align 4
    .globl  lower_bound
    .type   lower_bound, @function

# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
#
# System V AMD64 argument registers:
#   rdi = n
#   rsi = sorted
#   rdx = q
#   rcx = keys
#   r8  = idx
#
# Register use inside the function (all caller-saved, no stack needed):
#   rax = current key
#   r9  = mid / scratch
#   r10 = lo
#   r11 = hi
#   rdx = remaining number of keys
#   rcx = walking pointer over keys
#   r8  = walking pointer over idx

lower_bound:
    testq   %rdx, %rdx
    je      .Lret
.Louter:
    movq    (%rcx), %rax            # key = keys[t]
    xorl    %r10d, %r10d            # lo = 0
    movq    %rdi, %r11              # hi = n

.Lsearch:
    movq    %r11, %r9
    subq    %r10, %r9               # hi - lo (always >= 0)
    jle     .Lstore                 # lo >= hi: finished
    shrq    $1, %r9
    addq    %r10, %r9               # mid = lo + (hi - lo) / 2

    cmpq    %rax, (%rsi,%r9,8)      # compare sorted[mid] with key
    jl      .Ltake_right            # sorted[mid] < key
    movq    %r9, %r11               # hi = mid
    jmp     .Lsearch
.Ltake_right:
    leaq    1(%r9), %r10            # lo = mid + 1
    jmp     .Lsearch

.Lstore:
    movq    %r10, (%r8)             # idx[t] = lo
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jne     .Louter

.Lret:
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
