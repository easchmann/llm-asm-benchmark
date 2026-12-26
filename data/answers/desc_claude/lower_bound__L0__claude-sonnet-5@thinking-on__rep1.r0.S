    .text
    .globl lower_bound
    .type lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
    push    %rbx
    push    %r12

    xor     %r12, %r12          # t = 0

.outer:
    cmp     %rdx, %r12
    jge     .done                # if t >= q, done

    mov     (%rcx,%r12,8), %rax  # key = keys[t]
    xor     %r9, %r9             # lo = 0
    mov     %rdi, %r10           # hi = n

.inner:
    cmp     %r10, %r9
    jge     .store                # if lo >= hi, store

    mov     %r10, %r11
    sub     %r9, %r11            # r11 = hi - lo
    sar     $1, %r11             # r11 = (hi - lo) / 2
    add     %r9, %r11            # mid = lo + (hi - lo) / 2

    mov     (%rsi,%r11,8), %rbx  # rbx = sorted[mid]
    cmp     %rax, %rbx
    jl      .lo_update            # if sorted[mid] < key

    mov     %r11, %r10            # hi = mid
    jmp     .inner

.lo_update:
    lea     1(%r11), %r9          # lo = mid + 1
    jmp     .inner

.store:
    mov     %r9, (%r8,%r12,8)     # idx[t] = lo
    inc     %r12
    jmp     .outer

.done:
    pop     %r12
    pop     %rbx
    ret

    .size lower_bound, .-lower_bound
