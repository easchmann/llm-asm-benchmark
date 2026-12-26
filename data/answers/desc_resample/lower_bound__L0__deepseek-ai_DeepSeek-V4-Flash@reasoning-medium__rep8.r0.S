.text
.globl lower_bound
.type lower_bound, @function
lower_bound:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12    # n
    movq %rdx, %r13    # q
    movq %rcx, %r14    # keys
    movq %r8, %r15     # idx
    movq %rsi, %rbx    # sorted

    xorl %r9d, %r9d    # t = 0
.Lloop:
    cmpq %r9, %r13
    jge .Lend_loop
    movq (%r14, %r9, 8), %r10   # key = keys[t]

    xorl %r11d, %r11d  # lo = 0
    movq %r12, %rdx    # hi = n

.Lbin_loop:
    cmpq %r11, %rdx
    jge .Lbin_done
    movq %rdx, %rax
    subq %r11, %rax
    shrq $1, %rax
    addq %r11, %rax    # mid = lo + (hi-lo)/2

    movq (%rbx, %rax, 8), %rcx  # sorted[mid]
    cmpq %r10, %rcx
    jge .Lge
    leaq 1(%rax), %r11  # lo = mid+1
    jmp .Lbin_loop
.Lge:
    movq %rax, %rdx    # hi = mid
    jmp .Lbin_loop

.Lbin_done:
    movq %r11, (%r15, %r9, 8)   # idx[t] = lo
    incq %r9
    jmp .Lloop

.Lend_loop:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .note.GNU-stack,"",@progbits
