.section .text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    push %rbx
    push %r12
    push %r13
    push %r14

    mov %rdx, %r9          # q -> r9
    xor %r10, %r10         # t = 0

.loop_query:
    cmp %r10, %r9
    jge .done

    mov (%rcx,%r10,8), %r11    # key = keys[t]

    xor %rbx, %rbx        # low = 0
    mov %rdi, %r12        # high = n

.loop_bs:
    mov %rbx, %r13
    add %r12, %r13
    shr $1, %r13          # mid = (low + high) / 2

    mov (%rsi,%r13,8), %r14   # sorted[mid]

    cmp %r14, %r11
    lea 1(%r13), %r14     # mid + 1
    cmovl %r14, %rbx      # if sorted[mid] < key, low = mid + 1
    cmovge %r13, %r12     # if sorted[mid] >= key, high = mid

    cmp %rbx, %r12
    jl .loop_bs

    mov %rbx, (%r8,%r10,8)    # idx[t] = low

    inc %r10
    jmp .loop_query

.done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size lower_bound, .-lower_bound
