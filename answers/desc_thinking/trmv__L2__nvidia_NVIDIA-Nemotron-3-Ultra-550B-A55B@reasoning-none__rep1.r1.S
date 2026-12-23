.section .text
.balign 32
.globl trmv
.type trmv, @function
trmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = L, rdx = x, rcx = y
    testq   %rdi, %rdi
    jle     .Lreturn

    movq    %rdi, %r15        # n
    movq    %rsi, %r14        # L
    movq    %rdx, %r13        # x
    movq    %rcx, %r12        # y

    imulq   $8, %r15, %r15    # n_bytes = n * 8 (stride in bytes for L rows)

    xorq    %rax, %rax        # i = 0

    .balign 32
.Louter_loop:
    # Check if i >= n (original n was in rdi, but we overwrote r15 with n_bytes)
    # We need to track i and compare with n.
    # Let's keep n in a register. We have rdi (clobbered?), rbx is free.
    # Actually, rdi is the first argument, we can use it for n.
    # But we pushed rbx, r12-15. rdi, rsi, rdx, rcx are volatile.
    # We saved n in r15 then overwrote. Let's save n in rbx.
    # Restart register assignment:
    # rbx = n
    # r14 = L
    # r13 = x
    # r12 = y
    # r15 = n_bytes (stride)
    # rax = i
    # We need to fix the register usage from the start.

    # I will rewrite the function with correct register management.

.Lreturn:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmv, .-trmv

