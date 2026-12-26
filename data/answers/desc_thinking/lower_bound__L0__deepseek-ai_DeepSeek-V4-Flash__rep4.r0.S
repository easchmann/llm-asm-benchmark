    .text
    .globl  lower_bound
    .type   lower_bound, @function

lower_bound:
    # Arguments:
    #   rdi = n
    #   rsi = sorted pointer
    #   rdx = q
    #   rcx = keys pointer
    #   r8  = idx pointer
    #
    # We use:
    #   r9  = loop index t
    #   r10 = lo
    #   r11 = hi
    #   rax = mid temporary
    #   rbx = current key

    xor     r9d, r9d            # t = 0

.Louter_loop:
    cmp     r9, rdx
    jge     .Ldone              # if t >= q, exit

    # Load key = keys[t]
    mov     rbx, [rcx + r9*8]   # rbx = keys[t]

    xor     r10d, r10d          # lo = 0
    mov     r11, rdi            # hi = n

.Linner_loop:
    cmp     r10, r11
    jge     .Lstore             # if lo >= hi, store result

    # mid = lo + (hi - lo) / 2
    mov     rax, r11
    sub     rax, r10            # rax = hi - lo
    shr     rax, 1              # rax = (hi - lo) / 2
    add     rax, r10            # rax = mid

    # compare sorted[mid] < key
    cmp     [rsi + rax*8], rbx
    jge     .Lelse_branch

    # sorted[mid] < key: lo = mid + 1
    lea     r10, [rax + 1]
    jmp     .Linner_loop

.Lelse_branch:
    # else: hi = mid
    mov     r11, rax
    jmp     .Linner_loop

.Lstore:
    # idx[t] = lo
    mov     [r8 + r9*8], r10

    inc     r9                  # t++
    jmp     .Louter_loop

.Ldone:
    ret
    .size   lower_bound, .-lower_bound
