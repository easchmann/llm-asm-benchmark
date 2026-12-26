.globl lower_bound
.text
lower_bound:
    pushq %r12
    movq %rdi, %r12          # save n in callee-saved r12

.Lkey_loop:
    testq %rdx, %rdx
    jz .Lreturn

    movq (%rcx), %r10        # key = *keys
    xorl %r11d, %r11d        # lo = 0
    movq %r12, %rax          # hi = n

.Lsearch_loop:
    cmpq %rax, %r11
    jge .Lstore_result       # while (lo < hi)

    leaq (%r11,%rax), %r9
    shrq %r9                 # mid = (lo + hi) >> 1

    movq (%rsi,%r9,8), %rdi  # load sorted[mid] into scratch
    cmpq %r10, %rdi
    jge .Lset_hi
    leaq 1(%r9), %r11        # lo = mid + 1
    jmp .Lsearch_loop

.Lset_hi:
    movq %r9, %rax           # hi = mid
    jmp .Lsearch_loop

.Lstore_result:
    movq %r11, (%r8)         # *idx = lo
    addq $8, %rcx            # keys++
    addq $8, %r8             # idx++
    decq %rdx                # q--
    jnz .Lkey_loop

.Lreturn:
    popq %r12
    ret
.size lower_bound, .-lower_bound
