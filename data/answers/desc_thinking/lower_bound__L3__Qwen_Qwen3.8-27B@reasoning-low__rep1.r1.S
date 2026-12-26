.global lower_bound

lower_bound:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %r12              # r12 = sorted
    movq    %rcx, %r13              # r13 = keys
    movq    %r8,  %r14              # r14 = idx
    movq    %rdi, %r15              # r15 = n
    xorq    %rbx, %rbx              # rbx = j = 0

.outer_loop:
    cmpq    %rdx, %rbx
    jae     .done

    movq    (%r13, %rbx, 8), %rax   # rax = keys[j]
    xorq    %r9, %r9                # r9 = low = 0
    movq    %r15, %r10              # r10 = high = n

.binary_search:
    cmpq    %r10, %r9
    jae     .store_result

    leaq    (%r9, %r10), %r11       # r11 = low + high
    sarq    $1, %r11                # r11 = mid

    movq    (%r12, %r11, 8), %rcx   # rcx = sorted[mid]
    cmpq    %rax, %rcx              # compare sorted[mid] with key (signed)
    jge     .go_high                # if sorted[mid] >= key, go left

    leaq    (%r11, $1), %r9         # low = mid + 1
    jmp     .binary_search

.go_high:
    movq    %r11, %r10              # high = mid
    jmp     .binary_search

.store_result:
    movq    %r9, (%r14, %rbx, 8)   # idx[j] = low
    incq    %rbx
    jmp     .outer_loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
