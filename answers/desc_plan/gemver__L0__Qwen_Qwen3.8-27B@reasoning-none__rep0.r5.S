    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A, const double *u1,
#             const double *v1, const double *u2, const double *v2, double *w,
#             double *x, const double *y, const double *z)
#
# System V AMD64 ABI:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = A
#   r8  = u1
#   r9  = v1
#   [rsp+8]  = u2
#   [rsp+16] = v2
#   [rsp+24] = w
#   [rsp+32] = x
#   [rsp+40] = y
#   [rsp+48] = z

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $32, %rsp              # 16-byte aligned frame (rsp was 16-aligned at entry, now -32)

    # Save alpha and beta to stack
    movsd   %xmm0, -8(%rbp)        # alpha at [rbp-8]
    movsd   %xmm1, -16(%rbp)       # beta at [rbp-16]

    # Save callee-saved GPRs
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp              # extra alignment/space; rsp now 16-aligned

    # Load stack arguments
    # At entry, after push rbp:
    #   [rbp+8]  = u2
    #   [rbp+16] = v2
    #   [rbp+24] = w
    #   [rbp+32] = x
    #   [rbp+40] = y
    #   [rbp+48] = z

    # Assign registers:
    # rax = n
    # rbx = A
    # r12 = u1
    # r13 = v1
    # r14 = u2
    # r15 = v2
    # rcx = w
    # rdx = x
    # rsi = y
    # rdi = z
    # r10 = stride (8*n)
    # r11 = temp

    movq    %rdi, %rax             # n
    movq    %rcx, %rbx             # A
    movq    %r8,  %r12             # u1
    movq    %r9,  %r13             # v1
    movq    8(%rbp), %r14          # u2
    movq    16(%rbp), %r15         # v2
    movq    24(%rbp), %rcx         # w
    movq    32(%rbp), %rdx         # x
    movq    40(%rbp), %rsi         # y
    movq    48(%rbp), %rdi         # z

    # stride = 8 * n
    movq    %rax, %r10
    shlq    $3, %r10

    # BLOCK 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl    %ecx, %ecx             # i = 0
.b1_outer:
    cmpq    %rax, %rcx
    jge     .b2_start
    movsd   (%r12,%rcx,8), %xmm0   # u1[i]
    movsd   (%r14,%rcx,8), %xmm1   # u2[i]
    movq    %rcx, %r11
    imulq   %r10, %r11
    leaq    (%rbx,%r11), %r11      # r11 = &A[i*n]
    xorl    %edx, %edx             # j = 0
.b1_inner:
    cmpq    %rax, %rdx
    jge     .b1_next
    movsd   (%r13,%rdx,8), %xmm2
    movsd   (%r15,%rdx,8), %xmm3
    mulsd   %xmm2, %xmm0
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0
    movsd   (%r11,%rdx,8), %xmm4
    addsd   %xmm0, %xmm4
    movsd   %xmm4, (%r11,%rdx,8)
    incq    %rdx
    jmp     .b1_inner
.b1_next:
    incq    %rcx
    jmp     .b1_outer

    # BLOCK 2: x[i] += beta * sum_j(A[j*n+i] * y[j])
.b2_start:
    xorl    %ecx, %ecx             # i = 0
.b2_outer:
    cmpq    %rax, %rcx
    jge     .b3_start
    xorpd   %xmm0, %xmm0
    xorl    %edx, %edx             # j = 0
.b2_inner:
    cmpq    %rax, %rdx
    jge     .b2_next
    # A[j*n + i] = rbx + j*stride + i*8
    movq    %rdx, %r11
    imulq   %r10, %r11
    leaq    (%rbx,%r11), %r11
    addq    %rcx, %r11
    shlq    $3, %r11
    leaq    (%rbx,%r11), %r11
    movsd   (%r11), %xmm1
    movsd   (%rsi,%rdx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    jmp     .b2_inner
.b2_next:
    movsd   -16(%rbp), %xmm1       # beta
    mulsd   %xmm0, %xmm1
    movsd   (%rdx,%rcx,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .b2_outer

    # BLOCK 3: x[i] += z[i]
.b3_start:
    xorl    %ecx, %ecx             # i = 0
.b3_outer:
    cmpq    %rax, %rcx
    jge     .b4_start
    movsd   (%rdi,%rcx,8), %xmm0
    movsd   (%rdx,%rcx,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .b3_outer

    # BLOCK 4: w[i] += alpha * sum_j(A[i*n+j] * x[j])
.b4_start:
    xorl    %ecx, %ecx             # i = 0
.b4_outer:
    cmpq    %rax, %rcx
    jge     .done
    xorpd   %xmm0, %xmm0
    movq    %rcx, %r11
    imulq   %r10, %r11
    leaq    (%rbx,%r11), %r11      # r11 = &A[i*n]
    xorl    %edx, %edx             # j = 0
.b4_inner:
    cmpq    %rax, %rdx
    jge     .b4_next
    movsd   (%r11,%rdx,8), %xmm1
    movsd   (%rdx,%rdx,8), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rdx
    jmp     .b4_inner
.b4_next:
    movsd   -8(%rbp), %xmm1        # alpha
    mulsd   %xmm0, %xmm1
    movsd   (%rcx,%rcx,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rcx,%rcx,8)
    incq    %rcx
    jmp     .b4_outer

.done:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    addq    $32, %rsp
    popq    %rbp
    ret
    .size gemver, .-gemver
