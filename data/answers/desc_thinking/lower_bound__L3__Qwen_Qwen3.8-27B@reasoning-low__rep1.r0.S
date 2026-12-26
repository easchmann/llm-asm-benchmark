.global lower_bound

lower_bound:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov     r12, rsi          # r12 = sorted
    mov     r13, rcx          # r13 = keys
    mov     r14, r8           # r14 = idx
    mov     r15, rdi          # r15 = n
    xor     rbx, rbx          # rbx = j = 0

.outer_loop:
    cmp     rbx, rdx
    jae     .done

    mov     rax, [r13 + rbx*8]   # rax = keys[j]
    xor     r9, r9               # r9 = low = 0
    mov     r10, r15             # r10 = high = n

.binary_search:
    cmp     r9, r10
    jae     .store_result        # if low >= high, we're done

    lea     r11, [r9 + r10]     # r11 = low + high
    sar     r11, 1              # r11 = mid = (low + high) / 2

    mov     rcx, [r12 + r11*8]  # rcx = sorted[mid]
    cmp     rcx, rax            # compare sorted[mid] with key (signed)
    jge     .go_high            # if sorted[mid] >= key, go left

    lea     r9, [r11 + 1]       # low = mid + 1
    jmp     .binary_search

.go_high:
    mov     r10, r11            # high = mid
    jmp     .binary_search

.store_result:
    mov     [r14 + rbx*8], r9   # idx[j] = low
    inc     rbx
    jmp     .outer_loop

.done:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret
