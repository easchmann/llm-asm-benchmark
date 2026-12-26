.globl lower_bound
.text

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    testq   %rdx, %rdx
    jle     .Lreturn              # if q <= 0, nothing to do

.Louter_loop:
    movq    %rdi, %r9             # r9 = n (used as high bound for binary search)
    xorl    %r10d, %r10d          # r10 = low (0)
    movq    (%rcx), %r11          # r11 = keys[t]

.Linner_loop:
    movq    %r10, %rax
    addq    %r9, %rax
    shrq    %rax                  # mid = (low + high) / 2
    cmpq    %rax, %r9
    je      .Lfound               # if low == high (mid == high)

    cmpq    (%rsi,%rax,8), %r11
    jle     .Lgo_left
    leaq    1(%rax), %r10         # low = mid + 1
    jmp     .Linner_loop

.Lgo_left:
    movq    %rax, %r9             # high = mid
    jmp     .Linner_loop

.Lfound:
    movq    %r10, (%r8)           # idx[t] = low
    addq    $8, %rcx              # keys++
    addq    $8, %r8               # idx++
    decq    %rdx                  # q--
    jnz     .Louter_loop

.Lreturn:
    ret
