.globl lower_bound
.text
lower_bound:
    # System V: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

.Lkey_loop:
    testq %rdx, %rdx
    jz .Lreturn

    movq (%rcx), %r10          # r10 = *keys
    xorl %r11d, %r11d          # lo = 0
    movq %rdi, %rax            # hi = n

.Lsearch_loop:
    cmpq %rax, %r11
    jge .Lstore_result         # while (lo < hi)

    leaq (%r11,%rax), %r9
    shrq %r9                   # mid = (lo + hi) >> 1
    movq (%rsi,%r9,8), %rdx    # rdx = sorted[mid] (caller-saved, okay to clobber)
    cmpq %r10, %rdx
    jge .Lset_hi
    leaq 1(%r9), %r11          # lo = mid + 1
    jmp .Lsearch_loop

.Lset_hi:
    movq %r9, %rax             # hi = mid
    jmp .Lsearch_loop

.Lstore_result:
    movq %r11, (%r8)           # *idx = lo
    addq $8, %rcx              # keys++
    addq $8, %r8               # idx++
    decq %rdx                  # q--
    jnz .Lkey_loop

.Lreturn:
    ret
.size lower_bound, .-lower_bound
