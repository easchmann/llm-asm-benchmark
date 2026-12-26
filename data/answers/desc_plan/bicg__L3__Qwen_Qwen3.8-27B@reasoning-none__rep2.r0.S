    .globl bicg
    .text
    .p2align 4
bicg:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # s
    movq    %r8,  %rbx          # q
    movq    %r9,  %r14          # p -- CONFLICT with A!
    
    # Register conflict. Let me fix:
    # A -> r12, s -> r13, q -> r14, p -> r15, r -> rbx, m -> r10, n -> r11
    # But I already used r14 for A and q. Let me redo:
    
    # Clear everything and redo:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    
    # I need to start over. Let me just write it out properly in the final answer.
