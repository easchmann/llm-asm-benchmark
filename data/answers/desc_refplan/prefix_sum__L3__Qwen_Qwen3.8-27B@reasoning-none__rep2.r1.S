.section .text
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # rax = running sum
    # r8  = pointer to a[i]
    # r9  = pointer to out[i]
    
    xorl  %eax, %eax          # sum = 0
    leaq  0(%rsi), %r8        # r8 = a
    leaq  0(%rdx), %r9        # r9 = out
    
.Lloop:
    movq   (%r8), %r10         # r10 = a[i]
    addq   %r10, %rax          # sum += a[i]
    movq   %rax, (%r9)         # out[i] = sum
    addq   $8, %r8             # r8 += 8
    addq   $8, %r9             # r9 += 8
    decq   %rdi                # n--
    jne    .Lloop              # if n != 0, continue
    
    ret
