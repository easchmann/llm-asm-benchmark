    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # Save callee-saved registers we use
    push %rbx
    push %r12

    # Arguments:
    # rdi = n
    # rsi = sorted
    # rdx = q
    # rcx = keys
    # r8  = idx

    mov %rdx, %r12              # r12 = q
    xor %r9, %r9                # t = 0

.Lloop_t:
    cmp %r12, %r9
    jge .Ldone

    mov (%rcx,%r9,8), %rbx      # key = keys[t]

    xor %r10, %r10              # lo = 0
    mov %rdi, %r11              # hi = n

.Lbinary:
    cmp %r10, %r11
    jle .Lstore                 # while lo < hi

    # mid = lo + (hi - lo) / 2
    mov %r11, %rax
    sub %r10, %rax
    shr $1, %rax
    add %r10, %rax              # rax = mid

    cmp %rbx, (%rsi,%rax,8)     # sorted[mid] - key
    jge .Lset_hi                # if sorted[mid] >= key, go left

    lea 1(%rax), %r10           # lo = mid + 1
    jmp .Lbinary

.Lset_hi:
    mov %rax, %r11              # hi = mid
    jmp .Lbinary

.Lstore:
    mov %r10, (%r8,%r9,8)       # idx[t] = lo
    inc %r9
    jmp .Lloop_t

.Ldone:
    pop %r12
    pop %rbx
    ret
.size lower_bound, .-lower_bound
