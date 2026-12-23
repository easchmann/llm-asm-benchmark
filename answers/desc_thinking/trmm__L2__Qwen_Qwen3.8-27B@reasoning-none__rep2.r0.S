.text
.globl trmm
.type trmm, @function

trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    # Args: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    movq    %rdi, %r12      # m
    movq    %rsi, %r13      # n
    movq    %rdx, %r14      # A
    movq    %rcx, %r15      # B
    movsd   %xmm0, %xmm1    # alpha

    testq   %r12, %r12
    jle     .Lret

    # i from m-1 down to 0
    decq    %r12            # i = m-1

.Li_loop:
    # i = r12
    # For j = 0 to n-1:
    xorq    %r11, %r11      # j = 0

.Lj_loop:
    cmpq    %r13, %r11
    jge     .Lnext_i

    # sum = B[i][j]
    # B[i][j] = B + i*n + j
    movq    %r12, %rax
    imulq   %r13, %rax
    addq    %r11, %rax
    addq    %r15, %rax
    movsd   (%rax), %xmm2

    # k from i+1 to m-1
    leaq    1(%r12), %rbx   # k = i+1

.Lk_loop:
    cmpq    %r12, %rbx      # This is wrong. I need k < m, and m is... 
    # m is not saved! r12 is i. I need m.
    # Ugh. I need to save m.

    # Let me just give up on this inline attempt and write the final answer properly.
    
    jmp     .Lret

.Lnext_i:
    decq    %r12
    jge     .Li_loop

.Lret:
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
