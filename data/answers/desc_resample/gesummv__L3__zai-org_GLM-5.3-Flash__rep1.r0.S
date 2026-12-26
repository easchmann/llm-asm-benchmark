# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# Computes: y[i] = alpha * sum_j A[i][j]*x[j] + beta * sum_j B[i][j]*x[j]
#
# System V AMD64 register mapping:
#   rdi  = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi  = A
#   rdx  = B
#   rcx  = tmp    (not needed for this formulation)
#   r8   = x
#   r9   = y

    .text
    .globl gesummv
    .type   gesummv, @function
gesummv:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Set up persistent registers
    mov     %rdi, %rbx          # rbx = n
    mov     %r8,  %r13          # r13 = x (base pointer, rest every row)
    mov     %r9,  %r15          # r15 = y (write pointer)
    mov     %rsi, %r11          # r11 = pa (points at current row of A)
    mov     %rdx, %r12          # r12 = pb (points at current row of B)
    xor     %r10d, %r10d        # r10 = i = 0

.Lrow_loop:
    xorps   %xmm2, %xmm2        # accA = 0.0
    xorps   %xmm3, %xmm3        # accB = 0.0
    mov     %r13, %r14          # r14 = px (walking pointer into x)
    xor     %eax, %eax          # j = 0

.Lcol_loop:
    movsd   (%r14), %xmm4           # xmm4 = x[j]
    movsd   (%r11,%rax,8), %xmm5    # xmm5 = A_row[j]
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm2            # accA += A_row[j] * x[j]
    movsd   (%r12,%rax,8), %xmm6    # xmm6 = B_row[j]
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm3            # accB += B_row[j] * x[j]

    add     $8, %r14                # advance px
    inc     %rax                    # j++
    cmp     %rbx, %rax
    jl      .Lcol_loop

    # y[i] = alpha*accA + beta*accB
    mulsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   %xmm2, (%r15)
    add     $8, %r15                # advance y

    # Advance row pointers by n doubles
    lea     (%r11,%rbx,8), %r11
    lea     (%r12,%rbx,8), %r12

    inc     %r10                    # i++
    cmp     %rbx, %r10
    jl      .Lrow_loop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   gesummv, .-gesummv
