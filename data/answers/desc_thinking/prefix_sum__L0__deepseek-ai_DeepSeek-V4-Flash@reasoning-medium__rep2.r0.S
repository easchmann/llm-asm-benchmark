    .text
    .globl prefix_sum
# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
prefix_sum:
    xorl %ecx, %ecx         # long s = 0 (use rcx)
.Lloop2:
    cmpq $2, %rdi
    jb   .Ltail              # if n < 2, handle tail
    movdqu (%rsi), %xmm0     # load 2 longs: xmm0 = [a0, a1]
    movdqa %xmm0, %xmm1
    pslldq $8, %xmm1         # xmm1 = [0, a0]
    paddq %xmm1, %xmm0       # xmm0 = [a0, a0+a1]
    movq %rcx, %xmm1
    punpcklqdq %xmm1, %xmm1  # xmm1 = [s, s]
    paddq %xmm1, %xmm0       # xmm0 = [s+a0, s+a0+a1]
    movdqu %xmm0, (%rdx)     # store 2 output longs
    psrldq $8, %xmm0         # shift right by 8 bytes: low = high original
    movq %xmm0, %rcx         # s = s + a0 + a1
    addq $16, %rsi           # advance a by 2 longs
    addq $16, %rdx           # advance out by 2 longs
    subq $2, %rdi            # n -= 2
    jmp  .Lloop2
.Ltail:
    test %rdi, %rdi
    jz   .Ldone
    movq (%rsi), %rax
    addq %rcx, %rax
    movq %rax, (%rdx)
.Ldone:
    ret
