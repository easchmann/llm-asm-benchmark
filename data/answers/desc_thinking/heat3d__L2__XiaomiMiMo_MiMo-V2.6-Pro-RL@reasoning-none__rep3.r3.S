    .section .rodata
    .align 32
.Lc0125:
    .double 0.125, 0.125, 0.125, 0.125

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %rbp          # rbx = n? can't, need rbp for base; use rbx = n? 
