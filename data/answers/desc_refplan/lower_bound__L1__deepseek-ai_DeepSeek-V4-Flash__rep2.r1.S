.globl lower_bound
lower_bound:
    pushq %r12
    testq %rdx, %rdx
    jle .Lreturn
.Lkey_loop:
    movq (%rcx), %r10          # load current key
    xorl %r11d, %r11d          # lo = 0
    movq %rdi, %rax            # hi = n
.Lsearch:
    cmpq %rax, %r11
    jge .Lstore                # lo >= hi → done
    leaq (%r11,%rax), %r9
    shrq %r9                   # mid = (lo+hi)/2
    movq (%rsi,%r9,8), %r12    # load sorted[mid]
    cmpq %r10, %r12
    jge .Lhi_is_mid
    leaq 1(%r9), %r11          # lo = mid+1
    jmp .Lsearch
.Lhi_is_mid:
    movq %r9, %rax             # hi = mid
    jmp .Lsearch
.Lstore:
    movq %r11, (%r8)           # idx[t] = lo
    addq $8, %rcx              # advance keys pointer
    addq $8, %r8               # advance idx pointer
    decq %rdx                  # decrement counter
    jnz .Lkey_loop
.Lreturn:
    popq %r12
    ret
