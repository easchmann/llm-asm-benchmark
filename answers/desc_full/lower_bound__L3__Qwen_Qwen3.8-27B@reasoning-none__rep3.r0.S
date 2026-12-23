    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Arguments:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    push r12
    push r13
    push r14
    push r15

    # Save to callee-saved:
    # r12 = n
    mov r12, rdi
    # r13 = sorted
    mov r13, rsi
    # r14 = q
    mov r14, rdx
    # r15 = keys pointer (current)
    mov r15, rcx

    # rax = idx pointer (current)
    mov rax, r8

    test r14, r14
    jle .done

.outer_loop:
    # Load current key
    mov r11, [r15]   # r11 = key

    # Binary search: find first i in [0, n) such that sorted[i] >= key, or n if none
    # low = 0 (rcx), high = n (rdx)
    xor rcx, rcx        # low = 0
    mov rdx, r12        # high = n

.search:
    cmp rcx, rdx
    je .found
    # mid = (low + high) / 2
    mov rsi, rdx
    add rsi, rcx
    shr rsi, 1
    # sorted[si]
    lea rdi, [r13 + rsi*8]
    mov r10, [rdi]     # r10 = sorted[si]
    # If sorted[si] >= key, high = si; else low = si + 1
    cmp r10, r11
    jge .go_high
    lea rcx, [rsi + 1]
    jmp .search
.go_high:
    mov rdx, rsi
    jmp .search
.found:
    # rcx = result
    mov [rax], rcx
    add rax, 8
    add r15, 8
    dec r14
    test r14, r14
    jg .outer_loop

.done:
    pop r15
    pop r14
    pop r13
    pop r12
    ret

    .size lower_bound, .-lower_bound
