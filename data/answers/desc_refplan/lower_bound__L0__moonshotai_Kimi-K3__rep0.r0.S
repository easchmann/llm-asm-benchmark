    .text
    .globl  lower_bound
    .type   lower_bound, @function
# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#   r10 = current key, r11 = lo, rax = hi, r9 = mid
lower_bound:
    testq   %rdx, %rdx
    jle     .Ldone                  # (q >= 1 per contract; guard anyway)
.Louter:
    movq    (%rcx), %r10            # r10 = keys[t]
    xorl    %r11d, %r11d            # lo = 0
    movq    %rdi, %rax              # hi = n
.Linner:
    cmpq    %rax, %r11              # lo < hi ?
    jge     .Lstore                 # no: loop finished, result is lo
    movq    %rax, %r9
    subq    %r11, %r9               # hi - lo  (positive here)
    shrq    $1, %r9                 # (hi - lo) / 2
    addq    %r11, %r9               # mid = lo + (hi - lo) / 2
    cmpq    %r10, (%rsi,%r9,8)      # sorted[mid] < key ? (signed)
    jge     .Lhi                    # no: hi = mid
    leaq    1(%r9), %r11            # yes: lo = mid + 1
    jmp     .Linner
.Lhi:
    movq    %r9, %rax               # hi = mid
    jmp     .Linner
.Lstore:
    movq    %r11, (%r8)             # idx[t] = lo
    addq    $8, %rcx                # next key
    addq    $8, %r8                 # next output slot
    subq    $1, %rdx
    jnz     .Louter
.Ldone:
    ret
    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
