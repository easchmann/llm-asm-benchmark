# gesummv: y = alpha*A*x + beta*B*x
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# Integer args (SysV):
#   rdi = n
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y
# FP args:
#   xmm0 = alpha
#   xmm1 = beta

    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # Save callee-saved registers we use
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r13        # r13 = n
    mov     %rsi, %rbx        # rbx = rowA pointer (starts at A)
    mov     %rdx, %r12        # r12 = rowB pointer (starts at B)
    mov     %r8,  %r14        # r14 = x pointer
    mov     %r9,  %r15        # r15 = y pointer

    xor     %r10, %r10        # i = 0

outer_loop:
    cmp     %r13, %r10
    jge     done

    xorpd   %xmm2, %xmm2      # sum_a = 0
    xorpd   %xmm3, %xmm3      # sum_b = 0

    xor     %rax, %rax        # j = 0

inner_loop:
    cmp     %r13, %rax
    jge     inner_done

    movsd   (%rbx,%rax,8), %xmm4   # A[i*n+j]
    movsd   (%r14,%rax,8), %xmm5   # x[j]
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2            # sum_a += A[i*n+j]*x[j]

    movsd   (%r12,%rax,8), %xmm4   # B[i*n+j]
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3            # sum_b += B[i*n+j]*x[j]

    inc     %rax
    jmp     inner_loop

inner_done:
    mulsd   %xmm0, %xmm2      # alpha * sum_a
    mulsd   %xmm1, %xmm3      # beta  * sum_b
    addsd   %xmm3, %xmm2      # alpha*sum_a + beta*sum_b
    movsd   %xmm2, (%r15,%r10,8)

    # advance row pointers to next row (n doubles = n*8 bytes)
    lea     (%rbx,%r13,8), %rbx
    lea     (%r12,%r13,8), %r12

    inc     %r10
    jmp     outer_loop

done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size gesummv, .-gesummv
