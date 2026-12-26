    .text
    .globl gesummv
    .type gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# Integer args:  n -> rdi, A -> rsi, B -> rdx, tmp -> rcx, x -> r8, y -> r9
# FP args:       alpha -> xmm0, beta -> xmm1

gesummv:
    push    %r12
    push    %r13

    xor     %r10, %r10        # i = 0

.L_outer:
    cmp     %rdi, %r10
    jge     .L_done

    mov     %r10, %rax
    imul    %rdi, %rax         # rax = i*n
    lea     (%rsi,%rax,8), %r12   # r12 = &A[i*n]
    lea     (%rdx,%rax,8), %r13   # r13 = &B[i*n]

    xorpd   %xmm2, %xmm2        # sum_a
    xorpd   %xmm3, %xmm3        # sum_b

    xor     %r11, %r11          # j = 0

.L_inner:
    cmp     %rdi, %r11
    jge     .L_inner_done

    movsd   (%r12,%r11,8), %xmm4   # A[i*n+j]
    movsd   (%r8,%r11,8), %xmm5    # x[j]
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2

    movsd   (%r13,%r11,8), %xmm6   # B[i*n+j]
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm3

    inc     %r11
    jmp     .L_inner

.L_inner_done:
    movsd   %xmm2, %xmm7
    mulsd   %xmm0, %xmm7        # alpha * sum_a

    movsd   %xmm3, %xmm8
    mulsd   %xmm1, %xmm8        # beta * sum_b

    addsd   %xmm8, %xmm7
    movsd   %xmm7, (%r9,%r10,8) # y[i] = alpha*sum_a + beta*sum_b

    movsd   %xmm2, (%rcx,%r10,8) # tmp[i] = sum_a (scratch)

    inc     %r10
    jmp     .L_outer

.L_done:
    pop     %r13
    pop     %r12
    ret

    .size gesummv, .-gesummv
