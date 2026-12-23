    .text
    .globl lower_bound
    .type lower_bound,@function

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    push    %rbx
    push    %r12

    xor     %r9, %r9            # i = 0

.outer_loop:
    cmp     %rdx, %r9
    jge     .done

    mov     (%rcx, %r9, 8), %rax   # key = keys[i]

    xor     %r10, %r10            # lo = 0
    mov     %rdi, %r11             # hi = n

.inner_loop:
    cmp     %r11, %r10
    jge     .inner_done

    lea     (%r10, %r11), %rbx     # mid = lo + hi
    sar     $1, %rbx               # mid /= 2

    mov     (%rsi, %rbx, 8), %r12  # val = sorted[mid]

    cmp     %rax, %r12
    jl      .move_lo

    mov     %rbx, %r11             # hi = mid
    jmp     .inner_loop

.move_lo:
    lea     1(%rbx), %r10          # lo = mid + 1
    jmp     .inner_loop

.inner_done:
    mov     %r10, (%r8, %r9, 8)    # idx[i] = lo

    inc     %r9
    jmp     .outer_loop

.done:
    pop     %r12
    pop     %rbx
    ret

    .size lower_bound, .-lower_bound
