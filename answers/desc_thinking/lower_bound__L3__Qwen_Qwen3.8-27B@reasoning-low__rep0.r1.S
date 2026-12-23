.globl lower_bound
lower_bound:
    pushq %rbx
    pushq %r10
    pushq %r11
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %rbx       # rbx = n
    movq  %rsi, %r12       # r12 = sorted
    movq  %rdx, %r13       # r13 = q
    movq  %rcx, %r14       # r14 = keys
    movq  %r8,  %r15       # r15 = idx

    movq  $0, %r9          # r9 = i (outer loop counter)

.outer_loop:
    cmpq  %r9, %r13
    jge   .done

    movq  (%r14, %r9, 8), %r10   # r10 = keys[i]

    # Binary search: find first index where sorted[idx] >= key
    movq  $0, %rcx               # lo = 0
    movq  %rbx, %rdx             # hi = n

.binary_search:
    cmpq  %rcx, %rdx             # compute hi - lo
    jle   .store_result          # if hi <= lo (i.e. lo >= hi), done

    # mid = lo + (hi - lo) / 2
    movq  %rdx, %r11
    subq  %rcx, %r11
    shrq  $1, %r11
    addq  %rcx, %r11

    movq  (%r12, %r11, 8), %rax  # rax = sorted[mid]
    cmpq  %r10, %rax             # compute sorted[mid] - key
    jge   .go_left               # if sorted[mid] >= key, hi = mid

    # sorted[mid] < key: lo = mid + 1
    addq  $1, %r11
    movq  %r11, %rcx
    jmp   .binary_search

.go_left:
    movq  %r11, %rdx             # hi = mid
    jmp   .binary_search

.store_result:
    movq  %rcx, (%r15, %r9, 8)   # idx[i] = lo
    incq  %r9
    jmp   .outer_loop

.done:
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %r11
    popq  %r10
    popq  %rbx
    ret
