# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64:
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
.Lkey_loop:
    test %rdx, %rdx           # any keys left?
    jz  .Ldone

    mov  (%rcx), %r10         # r10 = key = keys[t]
    xor  %r11d, %r11d         # lo = 0
    mov  %rdi, %rax           # hi = n

.Lsearch:
    cmp  %rax, %r11           # lo < hi ?
    jae  .Lstore
    lea  (%r11,%rax,1), %r9   # mid = lo + hi   (cannot overflow)
    shr  $1, %r9              # mid = (lo + hi) >> 1
    cmp  %r10, (%rsi,%r9,8)   # compare signed: sorted[mid] vs key
    jge  .Lhi_down            # sorted[mid] >= key  -> hi = mid
    lea  1(%r9), %r11         # lo = mid + 1
    jmp  .Lsearch
.Lhi_down:
    mov  %r9, %rax            # hi = mid
    jmp  .Lsearch

.Lstore:
    mov  %r11, (%r8)          # idx[t] = lo
    add  $8, %rcx             # next key
    add  $8, %r8              # next idx slot
    dec  %rdx
    jmp  .Lkey_loop

.Ldone:
    ret
    .size lower_bound, .-lower_bound
