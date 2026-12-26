    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    # Arguments (System V ABI, x86-64):
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    # Save callee-saved registers we will clobber
    pushq r12
    pushq r13
    pushq r14
    pushq r15

    # Save to callee-saved:
    # r12 = n
    movq r12, rdi
    # r13 = sorted
    movq r13, rsi
    # r14 = q
    movq r14, rdx
    # r15 = keys pointer (current)
    movq r15, rcx

    # rax = idx pointer (current)
    movq rax, r8

    testq r14, r14
    jle .done

.outer_loop:
    # Load current key
    movq r11, [r15]   # r11 = key

    # Binary search: find first i in [0, n) such that sorted[i] >= key, or n if none
    # low = 0 (rcx), high = n (rdx)
    xorl ecx, ecx     # low = 0
    movq rdx, r12     # high = n

.search:
    cmpq rcx, rdx
    je .found
    # mid = (low + high) / 2
    movq rsi, rdx
    addq rsi, rcx
    shrq rsi, 1
    # sorted[si]
    leaq rdi, [r13 + rsi*8]
    movq r10, [rdi]   # r10 = sorted[si]
    # If sorted[si] >= key, high = si; else low = si + 1
    cmpq r10, r11
    jge .go_high
    leaq rcx, [rsi + 1]
    jmp .search
.go_high:
    movq rdx, rsi
    jmp .search
.found:
    # rcx = result
    movq [rax], rcx
    addq rax, 8
    addq r15, 8
    decq r14
    testq r14, r14
    jg .outer_loop

.done:
    popq r15
    popq r14
    popq r13
    popq r12
    ret

    .size lower_bound, .-lower_bound
