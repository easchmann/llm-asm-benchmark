    .text
    .globl trmv
    .type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    movq    %rdi, %r8          # n
    testq   %r8, %r8
    jle     .Ldone

    movq    %rsi, %r9          # L
    movq    %rdx, %r10         # x
    movq    %rcx, %r11         # y

    xorl    %eax, %eax         # i = 0

.Louter:
    cmpq    %r8, %rax
    jge     .Ldone

    # r12 = &L[i*n]
    movq    %r9, %r12
    movq    %r8, %r13
    imulq   %rax, %r13         # r13 = i * n
    leaq    0(,%r13,8), %r12   # byte offset = i*n*8
    addq    %r9, %r12          # r12 = L + i*n*8

    movq    %r10, %r14         # r14 = x
    xorps   %xmm0, %xmm0       # sum = 0
    xorl    %ecx, %ecx         # j = 0

.Linner:
    movsd   0(%r12,%rcx,8), %xmm1   # L[i*n + j]
    mulsd   0(%r14,%rcx,8), %xmm1   # * x[j]
    addsd   %xmm1, %xmm0            # sum += ...
    incl    %ecx
    cmpl    %eax, %ecx
    jle     .Linner

    movsd   %xmm0, 0(%r11,%rax,8)   # y[i] = sum

    incl    %rax
    jmp     .Louter

.Ldone:
    ret

    .size trmv, .-trmv
