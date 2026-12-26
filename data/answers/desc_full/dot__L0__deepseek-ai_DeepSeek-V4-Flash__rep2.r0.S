.globl dot
.section .text

dot:
    # rdi: long n
    # rsi: const double *x
    # rdx: const double *y

    xorps %xmm0, %xmm0          # s = 0.0
    xor %rcx, %rcx              # i = 0

.Lloop:
    cmp %rdi, %rcx
    jge .Ldone

    movsd (%rsi, %rcx, 8), %xmm1   # x[i]
    mulsd (%rdx, %rcx, 8), %xmm1   # x[i] * y[i]
    addsd %xmm1, %xmm0             # s += ...

    inc %rcx
    jmp .Lloop

.Ldone:
    ret
