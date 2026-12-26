# gesummv: y = alpha * A * x + beta * B * x
#
# Arguments (System V, x86-64):
#   rdi = n
#   rsi = alpha (in xmm0)
#   rdx = beta  (in xmm1)
#   rcx = A
#   r8  = B
#   r9  = tmp
#   [rsp+40] = x
#   [rsp+48] = y

    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Save callee-saved SSE registers
    movaps  %xmm6, -56(%rsp)
    movaps  %xmm7, -64(%rsp)

    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = A
    # r8  = B
    # r9  = tmp
    # Load x and y from stack (after 8 pushes, offset is 8*8 + 40 = 104, 112)
    movq    104(%rsp), %r10   # x
    movq    112(%rsp), %r11   # y

    movq    %rdi, %r12        # n
    movq    %rcx, %r13        # A
    movq    %r8,  %r14        # B
    movq    %r9,  %r15        # tmp

    # Save alpha and beta
    movapd  %xmm0, -72(%rsp)  # alpha
    movapd  %xmm1, -80(%rsp)  # beta

    # Loop over rows i = 0 to n-1
    xorl    %eax, %eax        # i = 0

.Louter:
    # Compute dot product of A row i with x
    xorpd   %xmm2, %xmm2      # sum_ax
    xorl    %ecx, %ecx        # j = 0

.Lax_j:
    # addr_A = &A[i*n + j]
    movq    %r12, %rdx
    imulq   %rax, %rdx        # i * n
    addq    %rcx, %rdx        # i*n + j
    shlq    $3, %rdx          # * 8
    addq    %r13, %rdx        # &A[i*n+j]
    movsd   (%rdx), %xmm3

    # addr_x = &x[j]
    movq    %rcx, %rdx
    shlq    $3, %rdx
    addq    %r10, %rdx
    movsd   (%rdx), %xmm4

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lax_j

    # tmp[i] = alpha * sum_ax
    movq    %rax, %rdx
    shlq    $3, %rdx
    addq    %r15, %rdx        # &tmp[i]
    mulsd   -72(%rsp), %xmm2  # alpha * sum_ax
    movsd   %xmm2, (%rdx)

    # Compute dot product of B row i with x
    xorpd   %xmm3, %xmm3      # sum_bx
    xorl    %ecx, %ecx        # j = 0

.Lbx_j:
    # addr_B = &B[i*n + j]
    movq    %r12, %rdx
    imulq   %rax, %rdx        # i * n
    addq    %rcx, %rdx        # i*n + j
    shlq    $3, %rdx
    addq    %r14, %rdx        # &B[i*n+j]
    movsd   (%rdx), %xmm4

    # addr_x = &x[j]
    movq    %rcx, %rdx
    shlq    $3, %rdx
    addq    %r10, %rdx
    movsd   (%rdx), %xmm5

    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3

    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lbx_j

    # y[i] = tmp[i] + beta * sum_bx
    movq    %rax, %rdx
    shlq    $3, %rdx
    addq    %r15, %rdx        # &tmp[i]
    movsd   (%rdx), %xmm2     # load tmp[i]
    mulsd   -80(%rsp), %xmm3  # beta * sum_bx
    addsd   %xmm3, %xmm2

    # store to y[i]
    movq    %rax, %rdx
    shlq    $3, %rdx
    addq    %r11, %rdx        # &y[i]
    movsd   %xmm2, (%rdx)

    incq    %rax
    cmpq    %r12, %rax
    jl      .Louter

.Ldone:
    # Restore callee-saved SSE registers
    movaps  -56(%rsp), %xmm6
    movaps  -64(%rsp), %xmm7

    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
