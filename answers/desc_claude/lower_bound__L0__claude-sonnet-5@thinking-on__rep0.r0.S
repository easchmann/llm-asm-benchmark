.globl lower_bound
.text
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    push %r12
    push %r13

    xor %r9, %r9            # t = 0

.outer:
    cmp %rdx, %r9
    jge .Lret

    xor %eax, %eax           # lo = 0
    mov %rdi, %r10           # hi = n
    mov (%rcx,%r9,8), %r11   # key = keys[t]

.inner:
    cmp %r10, %rax
    jge .Lstore

    mov %r10, %r12
    sub %rax, %r12
    sar $1, %r12
    add %rax, %r12            # mid = lo + (hi-lo)/2

    mov (%rsi,%r12,8), %r13   # sorted[mid]
    cmp %r11, %r13
    jl .Llower

    mov %r12, %r10            # hi = mid
    jmp .inner

.Llower:
    lea 1(%r12), %rax         # lo = mid + 1
    jmp .inner

.Lstore:
    mov %rax, (%r8,%r9,8)
    inc %r9
    jmp .outer

.Lret:
    pop %r13
    pop %r12
    ret
