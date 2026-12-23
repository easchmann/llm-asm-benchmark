.globl axpy
.text

axpy:
    # System V calling convention:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    # This implementation uses a simple scalar SSE2 loop for correctness.

    xor %rax, %rax          # i = 0
.Lloop:
    cmp %rdi, %rax          # i < n ?
    jge .Ldone
    movsd (%rsi, %rax, 8), %xmm1   # load x[i]
    movsd (%rdx, %rax, 8), %xmm2   # load y[i]
    mulsd %xmm0, %xmm1             # a * x[i]
    addsd %xmm1, %xmm2             # y[i] + a*x[i]
    movsd %xmm2, (%rdx, %rax, 8)   # store back
    inc %rax
    jmp .Lloop
.Ldone:
    ret
