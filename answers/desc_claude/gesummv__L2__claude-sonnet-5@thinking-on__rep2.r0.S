    .text
    .globl gesummv
    .type gesummv,@function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# Integer/pointer args: n->rdi, A->rsi, B->rdx, tmp->rcx, x->r8, y->r9
# FP args: alpha->xmm0, beta->xmm1

gesummv:
    push    %r12
    push    %r13
    push    %r14

    movapd  %xmm0, %xmm8      # alpha
    movapd  %xmm1, %xmm9      # beta

    xorq    %rax, %rax        # i = 0

outer_loop:
    cmpq    %rdi, %rax
    jge     end_outer

    movq    %rax, %r10
    imulq   %rdi, %r10        # r10 = i*n
    leaq    (%rsi, %r10, 8), %r12   # A_row = A + i*n
    leaq    (%rdx, %r10, 8), %r13   # B_row = B + i*n

    xorpd   %xmm2, %xmm2      # sum_a = 0
    xorpd   %xmm3, %xmm3      # sum_b = 0

    xorq    %r14, %r14        # j = 0

inner_loop:
    cmpq    %rdi, %r14
    jge     end_inner

    movsd   (%r12, %r14, 8), %xmm4   # A[i][j]
    movsd   (%r8, %r14, 8), %xmm5    # x[j]
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2             # sum_a += A[i][j]*x[j]

    movsd   (%r13, %r14, 8), %xmm6   # B[i][j]
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm3             # sum_b += B[i][j]*x[j]

    incq    %r14
    jmp     inner_loop

end_inner:
    movsd   %xmm2, (%rcx, %rax, 8)   # tmp[i] = sum_a

    movapd  %xmm8, %xmm7
    mulsd   %xmm2, %xmm7      # alpha*sum_a
    movapd  %xmm9, %xmm4
    mulsd   %xmm3, %xmm4      # beta*sum_b
    addsd   %xmm4, %xmm7
    movsd   %xmm7, (%r9, %rax, 8)    # y[i] = alpha*sum_a + beta*sum_b

    incq    %rax
    jmp     outer_loop

end_outer:
    pop     %r14
    pop     %r13
    pop     %r12
    ret

    .size gesummv, .-gesummv
