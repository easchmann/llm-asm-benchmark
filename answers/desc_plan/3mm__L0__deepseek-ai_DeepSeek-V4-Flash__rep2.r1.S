.text
.globl mm3
mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $96, %rsp

    # Store arguments passed in registers
    movq %rdi, 0(%rsp)      # ni
    movq %rsi, 8(%rsp)      # nj
    movq %rdx, 16(%rsp)     # nk
    movq %rcx, 24(%rsp)     # nl
    movq %r8, 32(%rsp)      # nm
    movq %r9, 40(%rsp)      # E

    # Load stack arguments correctly (current_rsp = original_rsp - 144)
    movq 152(%rsp), %rax    # A
    movq %rax, 48(%rsp)
    movq 160(%rsp), %rax    # B
    movq %rax, 56(%rsp)
    movq 168(%rsp), %rax    # F
    movq %rax, 64(%rsp)
    movq 176(%rsp), %rax    # C
    movq %rax, 72(%rsp)
    movq 184(%rsp), %rax    # D
    movq %rax, 80(%rsp)
    movq 192(%rsp), %rax    # G
    movq %rax, 88(%rsp)

    # ... rest of code ...
