    .text
    .globl prefix_sum
    .type prefix_sum, @function
prefix_sum:
    xorl    %r8d, %r8d              # i = 0
    movq    %rdi, %r9
    andq    $-2, %r9                # vector limit: n rounded down to even
    pxor    %xmm2, %xmm2            # running sum in both qword lanes = 0

    testq   %r9, %r9
    je      .Ltail

.Lvector_loop:
    movdqu  (%rsi,%r8,8), %xmm0     # [a[i], a[i+1]]
    movdqa  %xmm0, %xmm1
    pslldq  $8, %xmm1               # [0, a[i]]
    paddq   %xmm1, %xmm0            # [a[i], a[i] + a[i+1]]
    paddq   %xmm2, %xmm0            # add incoming running sum
    movdqu  %xmm0, (%rdx,%r8,8)

    pshufd  $0xee, %xmm0, %xmm2     # duplicate high qword in both lanes
    addq    $2, %r8
    cmpq    %r9, %r8
    jb      .Lvector_loop

.Ltail:
    cmpq    %rdi, %r8
    je      .Ldone

    movq    %xmm2, %rax             # sum through element i-1
    addq    (%rsi,%r8,8), %rax
    movq    %rax, (%rdx,%r8,8)

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
