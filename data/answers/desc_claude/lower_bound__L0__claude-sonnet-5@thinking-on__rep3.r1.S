.globl lower_bound
.text
.type lower_bound,@function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n
# rsi = sorted
# rdx = q
# rcx = keys
# r8  = idx

lower_bound:
    push    %r12
    push    %r13

    xor     %r9, %r9          # t = 0

.outer_loop:
    cmp     %rdx, %r9
    jge     .done

    mov     (%rcx,%r9,8), %r10   # key = keys[t]
    xor     %r11, %r11           # lo = 0
    mov     %rdi, %rax            # hi = n

.inner_loop:
    cmp     %rax, %r11
    jge     .store

    mov     %rax, %r12
    sub     %r11, %r12            # hi - lo
    sar     $1, %r12              # (hi - lo) / 2
    add     %r11, %r12            # mid = lo + (hi - lo) / 2

    mov     (%rsi,%r12,8), %r13   # sorted[mid]
    cmp     %r10, %r13
    jl      .less

    mov     %r12, %rax            # hi = mid
    jmp     .inner_loop

.less:
    lea     1(%r12), %r11         # lo = mid + 1
    jmp     .inner_loop

.store:
    mov     %r11, (%r8,%r9,8)     # idx[t] = lo
    inc     %r9
    jmp     .outer_loop

.done:
    pop     %r13
    pop     %r12
    ret

.size lower_bound, .-lower_bound
