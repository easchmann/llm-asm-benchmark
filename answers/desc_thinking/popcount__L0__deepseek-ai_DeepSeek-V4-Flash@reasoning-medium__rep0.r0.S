.globl popcount
.text
popcount:
    testq   %rdi, %rdi          # if n <= 0, return (safety)
    jle     .Lend
    xorl    %eax, %eax          # i = 0

.Lloop:
    movq    (%rsi,%rax,8), %rcx # v = a[i]
    xorl    %r8d, %r8d          # c = 0
.Lwhile:
    testq   %rcx, %rcx          # v == 0 ?
    je      .Ldone_count
    leaq    -1(%rcx), %r9       # r9 = v - 1
    andq    %r9, %rcx           # v &= v - 1
    incq    %r8                 # c++
    jmp     .Lwhile

.Ldone_count:
    movq    %r8, (%rdx,%rax,8)  # counts[i] = c
    incq    %rax                # i++
    cmpq    %rax, %rdi          # n - i (signed)
    jg      .Lloop              # loop while i < n

.Lend:
    ret
