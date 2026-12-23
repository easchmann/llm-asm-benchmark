# gesummv.S
# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# Arguments (SysV AMD64):
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y

    .text
    .globl gesummv
    .type gesummv,@function

gesummv:
    pushq   %r12
    pushq   %r13

    testq   %rdi, %rdi
    jle     .Ldone

    # Keep alpha/beta in registers not clobbered by inner loop computations.
    movsd   %xmm0, %xmm14          # xmm14 = alpha
    movsd   %xmm1, %xmm15          # xmm15 = beta

    xorq    %r10, %r10             # r10 = i = 0

.Louter:
    cmpq    %rdi, %r10
    jge     .Ldone

    movq    %r10, %rax
    imulq   %rdi, %rax             # rax = i*n
    leaq    (%rsi,%rax,8), %r12    # r12 = &A[i*n]
    leaq    (%rdx,%rax,8), %r13    # r13 = &B[i*n]

    xorpd   %xmm2, %xmm2           # suma = 0
    xorpd   %xmm3, %xmm3           # sumb = 0
    xorq    %r11, %r11             # j = 0

.Linner:
    cmpq    %rdi, %r11
    jge     .Linner_done

    movsd   (%r12,%r11,8), %xmm4   # A[i][j]
    movsd   (%r8,%r11,8), %xmm5    # x[j]
    mulsd   %xmm5, %xmm4           # A[i][j]*x[j]
    addsd   %xmm4, %xmm2           # suma += ...

    movsd   (%r13,%r11,8), %xmm6   # B[i][j]
    mulsd   %xmm5, %xmm6           # B[i][j]*x[j]
    addsd   %xmm6, %xmm3           # sumb += ...

    incq    %r11
    jmp     .Linner

.Linner_done:
    movsd   %xmm2, (%rcx,%r10,8)   # tmp[i] = suma

    mulsd   %xmm14, %xmm2          # alpha*suma
    mulsd   %xmm15, %xmm3          # beta*sumb
    addsd   %xmm3, %xmm2           # y_val = alpha*suma + beta*sumb
    movsd   %xmm2, (%r9,%r10,8)    # y[i] = y_val

    incq    %r10
    jmp     .Louter

.Ldone:
    popq    %r13
    popq    %r12
    ret

    .size gesummv, .-gesummv
