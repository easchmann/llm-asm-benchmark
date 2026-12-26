.globl lower_bound
.type lower_bound, @function

lower_bound:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Arguments (System V ABI):
    #   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    mov %rdi, %rbx          # rbx = n
    mov %rsi, %r12          # r12 = sorted
    mov %rdx, %r13          # r13 = q
    mov %rcx, %r14          # r14 = keys
    mov %r8,  %r15          # r15 = idx

    xor %r10, %r10          # r10 = i (key index)

.key_loop:
    cmp %r13, %r10          # computes i - q
    jge .done               # if i >= q, done

    # Load current key
    mov (%r14,%r10,8), %r9  # r9 = keys[i]

    # Binary search: find first pos where sorted[pos] >= key
    xor %r11, %r11          # r11 = low = 0
    mov %rbx, %rax          # rax = high = n

.bs_loop:
    cmp %rax, %r11          # computes low - high
    jge .bs_done            # if low >= high, done

    # mid = (low + high) >> 1
    mov %r11, %rcx
    add %rax, %rcx
    sar $1, %rcx            # rcx = mid

    # Compare sorted[mid] with key
    mov (%r12,%rcx,8), %rdx # rdx = sorted[mid]
    cmp %r9, %rdx
    jge .go_high            # sorted[mid] >= key -> high = mid

    # sorted[mid] < key -> low = mid + 1
    inc %rcx
    mov %rcx, %r11
    jmp .bs_loop

.go_high:
    mov %rcx, %rax          # high = mid
    jmp .bs_loop

.bs_done:
    # r11 = low = answer (first index where sorted[idx] >= key, or n)
    mov %r11, (%r15,%r10,8) # idx[i] = low

    inc %r10
    jmp .key_loop

.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
