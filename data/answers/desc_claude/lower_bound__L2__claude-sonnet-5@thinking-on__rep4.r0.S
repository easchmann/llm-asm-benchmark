.globl lower_bound
.type lower_bound,@function
lower_bound:
    push %r12
    push %r13

    xor %r9, %r9              # t = 0

.Louter:
    cmp %rdx, %r9
    jge .Ldone

    mov (%rcx,%r9,8), %r12    # key = keys[t]
    xor %r10, %r10            # lo = 0
    mov %rdi, %r11            # hi = n

.Linner:
    cmp %r11, %r10
    jge .Lstore

    mov %r10, %rax
    add %r11, %rax
    shr $1, %rax              # mid = (lo + hi) / 2

    mov (%rsi,%rax,8), %r13   # sorted[mid]
    cmp %r12, %r13
    jge .Lhigh

    lea 1(%rax), %r10         # lo = mid + 1
    jmp .Linner

.Lhigh:
    mov %rax, %r11            # hi = mid
    jmp .Linner

.Lstore:
    mov %r10, (%r8,%r9,8)     # idx[t] = lo
    inc %r9
    jmp .Louter

.Ldone:
    pop %r13
    pop %r12
    ret
