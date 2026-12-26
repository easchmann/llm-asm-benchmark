    .text
    .globl gesummv
    .type gesummv, @function

# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# Arguments (System V AMD64):
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y

gesummv:
    push    %r12
    push    %r13
    push    %r14

    xorq    %rax, %rax          # i = 0

.Louter:
    cmpq    %rdi, %rax
    jge     .Lend

    movq    %rax, %r11
    imulq   %rdi, %r11          # r11 = i*n

    leaq    (%rsi,%r11,8), %r12 # pA = &A[i*n]
    leaq    (%rdx,%r11,8), %r13 # pB = &B[i*n]
    movq    %r8, %r14           # pX = &x[0]

    xorpd   %xmm2, %xmm2        # sum_a = 0
    xorpd   %xmm3, %xmm3        # sum_b = 0

    xorq    %r10, %r10          # j = 0

.Linner:
    cmpq    %rdi, %r10
    jge     .Linner_end

    movsd   (%r12,%r10,8), %xmm4   # A[i*n+j]
    movsd   (%r14,%r10,8), %xmm5   # x[j]
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2            # sum_a += A[i,j]*x[j]

    movsd   (%r13,%r10,8), %xmm6   # B[i*n+j]
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm3            # sum_b += B[i,j]*x[j]

    incq    %r10
    jmp     .Linner

.Linner_end:
    movsd   %xmm2, (%rcx,%rax,8)    # tmp[i] = sum_a

    movapd  %xmm2, %xmm7
    mulsd   %xmm0, %xmm7            # alpha * sum_a

    movapd  %xmm3, %xmm4
    mulsd   %xmm1, %xmm4            # beta * sum_b

    addsd   %xmm4, %xmm7            # alpha*sum_a + beta*sum_b
    movsd   %xmm7, (%r9,%rax,8)     # y[i] = result

    incq    %rax
    jmp     .Louter

.Lend:
    pop     %r14
    pop     %r13
    pop     %r12
    ret

    .size gesummv, .-gesummv
