# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# For each key t: idx[t] = lower_bound of keys[t] in sorted[0..n-1]
# (first index i such that sorted[i] >= keys[t], or n if none).

    .text
    .globl lower_bound
    .p2align 4
lower_bound:
    # System V: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    # rdi holds n for the whole function (never overwritten)
    # rdx    = number of keys remaining
    # rcx    = current key pointer   (advance 8 per key)
    # r8     = current idx pointer   (advance 8 per key)
    # r10    = current key
    # r11    = lo
    # rax    = hi
    # r9     = mid
    testq %rdx, %rdx
    jz    .Ldone

.Louter:
    movq  (%rcx), %r10          # key = *keys
    xorq  %r11, %r11            # lo = 0
    movq  %rdi, %rax            # hi = n

.Linner:
    cmpq  %rax, %r11            # lo < hi ?  (signed)
    jge   .Lstore
    # mid = lo + (hi - lo) / 2
    movq  %rax, %r9
    subq  %r11, %r9             # hi - lo (non-negative)
    shrq  $1, %r9
    addq  %r11, %r9
    # sorted[mid] < key ?
    cmpq  %r10, (%rsi,%r9,8)    # flags = sorted[mid] - key
    jl    .Lmove_lo             # sorted[mid] < key  -> lo = mid + 1
    movq  %r9, %rax             # else               -> hi = mid
    jmp   .Linner

.Lmove_lo:
    leaq  1(%r9), %r11          # lo = mid + 1
    jmp   .Linner

.Lstore:
    movq  %r11, (%r8)           # idx[t] = lo
    addq  $8, %rcx
    addq  $8, %r8
    decq  %rdx
    jnz   .Louter

.Ldone:
    ret
