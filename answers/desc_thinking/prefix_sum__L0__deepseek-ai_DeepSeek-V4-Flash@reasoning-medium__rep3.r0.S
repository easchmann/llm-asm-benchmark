.globl prefix_sum
.text
prefix_sum:
    movq    %rdx, %r8          # r8 = out pointer
    xorl    %eax, %eax        # s = 0
    xorl    %ecx, %ecx        # i = 0
.Lloop:
    cmpq    %rdi, %rcx        # while (i < n)
    jge     .Ldone
    movq    (%rsi,%rcx,8), %rdx  # load a[i]
    addq    %rdx, %rax           # s += a[i]
    movq    %rax, (%r8,%rcx,8)   # out[i] = s
    incq    %rcx
    jmp     .Lloop
.Ldone:
    ret
.size prefix_sum, .-prefix_sum
