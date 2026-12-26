.globl scal
.text
scal:
    # rdi = n, xmm0 = a, rdx = x
    movq %rdi, %rcx          # rcx = n
    movq %rdx, %rsi          # rsi = x

    testq %rcx, %rcx
    jle .L_done              # if n <= 0, return

    xorl %eax, %eax          # i = 0
.L_loop:
    cmpq %rcx, %rax
    jge .L_done              # if i >= n, exit

    movsd (%rsi,%rax,8), %xmm1   # load x[i]
    mulsd %xmm0, %xmm1           # multiply by a
    movsd %xmm1, (%rsi,%rax,8)   # store back

    incq %rax
    jmp .L_loop

.L_done:
    ret
