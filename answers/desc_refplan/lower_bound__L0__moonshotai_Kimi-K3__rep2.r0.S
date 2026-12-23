    .text
    .globl  lower_bound
    .type   lower_bound, @function
# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#   r10 = current key, r11 = lo, rax = hi, r9 = mid
#   Only caller-saved registers are used.
lower_bound:
    testq   %rdx, %rdx
    je      .Ldone
.Louter:
    movq    (%rcx), %r10        # key = keys[t]
    xorl    %r11d, %r11d        # lo = 0
    movq    %rdi, %rax          # hi = n
.Lsearch:
    cmpq    %rax, %r11          # lo - hi
    jge     .Lstore             # exit when lo >= hi
    movq    %rax, %r9
    subq    %r11, %r9           # hi - lo (non-negative)
    shrq    $1, %r9             # (hi - lo) / 2
    addq    %r11, %r9           # mid = lo + (hi - lo) / 2
    cmpq    %r10, (%rsi,%r9,8)  # sorted[mid] - key (signed)
    jl      .Lless              # sorted[mid] < key
    movq    %r9, %rax           # else hi = mid
    jmp     .Lsearch
.Lless:
    leaq    1(%r9), %r11        # lo = mid + 1
    jmp     .Lsearch
.Lstore:
    movq    %r11, (%r8)         # idx[t] = lo
    addq    $8, %rcx            # keys++
    addq    $8, %r8             # idx++
    decq    %rdx                # --q
    jne     .Louter
.Ldone:
    ret
    .size   lower_bound, .-lower_bound
