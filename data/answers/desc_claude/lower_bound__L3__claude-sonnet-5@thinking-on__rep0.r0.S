    .text
    .globl lower_bound
    .type lower_bound,@function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
    push    %r12

    xor     %rax, %rax          # i = 0

.Louter:
    cmp     %rdx, %rax
    jge     .Ldone               # if i >= q, finished

    mov     (%rcx,%rax,8), %r9   # key = keys[i]
    xor     %r10, %r10           # lo = 0
    mov     %rdi, %r11           # hi = n

.Linner:
    cmp     %r11, %r10
    jge     .Lstore              # while (lo < hi)

    lea     (%r10,%r11,1), %r12  # mid = lo + hi
    shr     $1, %r12             # mid >>= 1

    cmp     %r9, (%rsi,%r12,8)   # compare sorted[mid] against key
    jl      .Lsetlo              # if sorted[mid] < key: lo = mid + 1

    mov     %r12, %r11           # else hi = mid
    jmp     .Linner

.Lsetlo:
    lea     1(%r12), %r10        # lo = mid + 1
    jmp     .Linner

.Lstore:
    mov     %r10, (%r8,%rax,8)   # idx[i] = lo
    inc     %rax
    jmp     .Louter

.Ldone:
    pop     %r12
    ret

    .size lower_bound, .-lower_bound
