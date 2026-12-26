# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64: n -> rdi, sorted -> rsi, q -> rdx, keys -> rcx, idx -> r8
    .text
    .globl lower_bound
    .type  lower_bound, @function
lower_bound:
    # rdx = number of keys remaining
.Lkey_loop:
    test %rdx, %rdx
    jz   .Ldone

    mov  (%rcx), %r10          # r10 = keys[t]
    xor  %r11, %r11            # lo = 0
    mov  %rdi, %rax            # hi = n

.Lsearch_loop:
    cmp  %rax, %r11
    jae  .Lstore               # lo >= hi -> done
    mov  %rax, %r9
    sub  %r11, %r9             # hi - lo
    shr  $1, %r9               # (hi - lo) / 2
    add  %r11, %r9             # mid = lo + (hi - lo) / 2
    cmp  %r10, (%rsi,%r9,8)    # compare sorted[mid] with key (signed)
    jge  .Lhi                  # sorted[mid] >= key -> hi = mid
    lea  1(%r9), %r11          # sorted[mid] < key -> lo = mid + 1
    jmp  .Lsearch_loop
.Lhi:
    mov  %r9, %rax
    jmp  .Lsearch_loop

.Lstore:
    mov  %r11, (%r8)           # idx[t] = lo
    add  $8, %rcx              # advance keys
    add  $8, %r8               # advance idx
    dec  %rdx                  # next key
    jmp  .Lkey_loop

.Ldone:
    ret
    .size lower_bound, .-lower_bound
