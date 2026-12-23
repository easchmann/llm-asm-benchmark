    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12      # r12 = n
    mov %rsi, %r13      # r13 = sorted
    mov %rdx, %r14      # r14 = q
    mov %rcx, %r15      # r15 = keys
    mov %r8, %rbx       # rbx = idx

    xor %rcx, %rcx      # i = 0

.key_loop:
    cmp %r14, %rcx
    je .done

    mov (%r15, %rcx, 8), %rax   # key = keys[i]
    xor %rdx, %rdx              # lo = 0
    mov %r12, %r11              # hi = n

.bs_loop:
    cmp %r11, %rdx              # if lo >= hi, done
    jge .bs_done

    # mid = lo + (hi - lo) / 2
    mov %r11, %r10
    sub %rdx, %r10
    shr $1, %r10
    add %rdx, %r10              # r10 = mid

    mov (%r13, %r10, 8), %r9    # r9 = sorted[mid]
    cmp %rax, %r9               # compare sorted[mid] with key
    jl .go_lo                   # if sorted[mid] < key, go right
    mov %r10, %r11              # hi = mid
    jmp .bs_loop
.go_lo:
    inc %r10
    mov %r10, %rdx              # lo = mid + 1
    jmp .bs_loop

.bs_done:
    mov %rdx, (%rbx, %rcx, 8)   # idx[i] = lo
    inc %rcx
    jmp .key_loop

.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size lower_bound, .-lower_bound
