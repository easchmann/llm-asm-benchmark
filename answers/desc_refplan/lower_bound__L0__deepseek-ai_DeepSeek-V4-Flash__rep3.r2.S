.globl lower_bound

lower_bound:
    pushq %r12                 # save callee-saved register
    testq %rdx, %rdx
    jle .L_return_pop

.L_key_loop:
    movq (%rcx), %r10          # r10 = keys[t]
    xorl %r11d, %r11d          # lo = 0
    movq %rdi, %rax            # hi = n

.L_search:
    cmpq %rax, %r11
    jge .L_store

    movq %rax, %r9
    subq %r11, %r9             # r9 = hi - lo
    shrq %r9                   # r9 = (hi - lo) / 2
    addq %r11, %r9             # r9 = mid

    movq (%rsi,%r9,8), %r12    # r12 = sorted[mid]
    cmpq %r10, %r12
    jge .L_hi_mid

.L_lo_mid:
    leaq 1(%r9), %r11          # lo = mid + 1
    jmp .L_search

.L_hi_mid:
    movq %r9, %rax             # hi = mid
    jmp .L_search

.L_store:
    movq %r11, (%r8)           # idx[t] = lo
    leaq 8(%rcx), %rcx
    leaq 8(%r8), %r8
    decq %rdx
    jnz .L_key_loop

.L_return_pop:
    popq %r12
    ret
