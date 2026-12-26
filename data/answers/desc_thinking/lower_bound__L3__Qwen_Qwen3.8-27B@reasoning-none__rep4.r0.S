    .text
    .globl lower_bound
    .type lower_bound, @function

lower_bound:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12
    movq %rsi, %r13
    movq %rdx, %r14
    movq %rcx, %r15
    movq %r8,  %rbx

    testq %r14, %r14
    jz  .Ldone
    testq %r12, %r12
    jz  .Lall_n

.Lkey_loop:
    movq (%r15), %r11
    movq $0, %r9
    movq %r12, %r10

.Lbin:
    cmpq %r10, %r9
    jge .Lfound
    leaq (%r9, %r10), %rax
    sarq %rax, 1
    # Save hi to stack temporarily
    movq %r10, -8(%rsp)
    movq (%r13, %rax, 8), %r10
    cmpq %r11, %r10
    jge .Lhi_is_mid
    # sorted[mid] < key: lo = mid + 1
    addq $1, %rax
    movq %rax, %r9
    jmp .Lbin_restore
.Lhi_is_mid:
    # sorted[mid] >= key: hi = mid
    movq %r10, %r10  # hi = mid (r10 already has sorted[mid]... wait no)
    # r10 = sorted[mid], but I need hi = mid = original rax
    # I lost rax? No, rax still has mid.
    movq %rax, %r10

.Lbin_restore:
    movq -8(%rsp), %r10   # restore hi -- but we just set it!
    # This is wrong. Let me just not use stack and be smarter.
    
    # I'll restructure: use %rax for mid, and compare without needing an extra reg for sorted[mid]
    # by using a cmp that loads into a temp we don't care about? No.
    
    # Actually the simplest: just save hi on stack.
    # But the restore logic above is broken.

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size lower_bound, .-lower_bound
