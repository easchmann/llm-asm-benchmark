# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64: n=%rdi, sorted=%rsi, q=%rdx, keys=%rcx, idx=%r8
    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    # guard against q == 0 (spec says q >= 1, but harmless)
    test %rdx, %rdx
    je .Ldone

    # %rdx = remaining key count
    # %rcx walks keys, %r8 walks idx
    # %r10 = current key
    # %r11 = lo, %rax = hi, %r9 = mid
.Lkey_loop:
    mov  (%rcx), %r10          # key = keys[t]
    xor  %r11, %r11            # lo = 0
    mov  %rdi, %rax            # hi = n

.Lsearch:
    cmp  %rax, %r11            # lo < hi ?
    jae  .Lstore
    mov  %rax, %r9             # mid = hi - lo
    sub  %r11, %r9
    shr  $1, %r9               # (hi - lo) / 2   (hi(lo)... always non-negative)
    add  %r11, %r9             # mid = lo + (hi - lo) / 2
    cmp  %r10, (%rsi,%r9,8)    # sorted[mid] - key
    jl   .Lgo_right            # sorted[mid] < key (signed)
    mov  %r9, %rax             # else hi = mid
    jmp  .Lsearch
.Lgo_right:
    lea  1(%r9), %r11          # lo = mid + 1
    jmp  .Lsearch

.Lstore:
    mov  %r11, (%r8)           # idx[t] = lo
    add  $8, %rcx
    add  $8, %r8
    dec  %rdx
    jne  .Lkey_loop
.Ldone:
    ret
    .size lower_bound, .-lower_bound
