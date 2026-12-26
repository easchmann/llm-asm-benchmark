    .section .text
    .globl prefix_sum
    .type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # rcx = index i
    # rax = running sum
    # r8  = pointer to a[i] / out[i] (or we use base registers)
    
    xorl  %ecx, %ecx          # i = 0
    xorl  %eax, %eax          # sum = 0
.Lloop:
    movslq %ecx, %r8          # sign-extend i to 64-bit (though i is non-negative)
    imulq  $8, %r8, %r8       # r8 = i * 8
    movq   (%rsi,%r8), %r8    # r8 = a[i]
    addq   %r8, %rax          # sum += a[i]
    movq   %rax, (%rdx,%r8)   # out[i] = sum
    incl   %ecx               # i++
    cmpq   %rdi, %rcx         # compare i with n (n is in rdi)
    jl     .Lloop             # if i < n, continue
    ret
