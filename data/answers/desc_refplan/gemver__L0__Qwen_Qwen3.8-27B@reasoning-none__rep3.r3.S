.text
.globl gemver

gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $32, %rsp
    movsd   %xmm0, (%rsp)
    movsd   %xmm1, 8(%rsp)
    movq    %rcx, 16(%rsp)     # save v1
    movq    %r9, 24(%rsp)      # save v2
    andq    $-32, %rsp

    movq    64(%rsp), %r10
    movq    72(%rsp), %r11
    movq    80(%rsp), %rbx
    movq    88(%rsp), %r12
    movq    %rdi, %r13
    movq    %rsi, %r15
    movq    %rdx, %r14         # u1
    movq    16(%rsp), %rcx     # v1
    movq    24(%rsp), %r9      # v2
    movq    %r8, %r8           # u2 -- r8 is caller-saved, but let me save it too
    # Actually r8 = u2, let me save it
    # Let me add another 8 bytes
