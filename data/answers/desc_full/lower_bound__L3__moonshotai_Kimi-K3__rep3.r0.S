    .text
    .globl  lower_bound
    .type   lower_bound, @function
# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    push    %rbx
    xor     %r9d, %r9d              # i = 0
.outer:
    cmp     %rdx, %r9
    jae     .done                   # while (i < q)
    mov     (%rcx,%r9,8), %rax      # key = keys[i]
    xor     %r10d, %r10d            # lo = 0
    mov     %rdi, %r11              # hi = n
.inner:
    cmp     %r11, %r10
    jae     .store                  # while (lo < hi)
    mov     %r11, %rbx
    sub     %r10, %rbx
    shr     %rbx
    add     %r10, %rbx              # mid = lo + (hi - lo) / 2
    cmp     %rax, (%rsi,%rbx,8)     # sorted[mid] >= key ? (signed)
    jge     .go_left
    lea     1(%rbx), %r10           # lo = mid + 1
    jmp     .inner
.go_left:
    mov     %rbx, %r11              # hi = mid
    jmp     .inner
.store:
    mov     %r10, (%r8,%r9,8)       # idx[i] = lo
    inc     %r9
    jmp     .outer
.done:
    pop     %rbx
    ret
    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
