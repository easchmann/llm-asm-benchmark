# gesummv: y = alpha * A * x + beta * B * x
#
# Arguments (System V, x86-64):
#   rdi = n
#   rsi = alpha (in xmm0)
#   rdx = beta  (in xmm1)
#   rcx = A
#   r8  = B
#   r9  = tmp
#   [rsp+8]  = x
#   [rsp+16] = y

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
    movaps  %xmm6, -64(%rsp)
    movaps  %xmm7, -72(%rsp)

    # Load x and y from stack
    # After 8 pushes, the stack pointer has moved down by 64 bytes.
    # The original arguments were at:
    #   [rsp_orig+8] = x
    #   [rsp_orig+16] = y
    # Now rsp = rsp_orig - 64, so:
    #   x is at [rsp + 64 + 8] = [rsp + 72]
    #   y is at [rsp + 64 + 16] = [rsp + 80]
    movq    72(%rsp), %r10   # x
    movq    80(%rsp), %r11   # y

    movq    %rdi, %r12        # n
    movq    %rcx, %r13        # A
    movq    %r8,  %r14        # B
    movq    %r9,  %r15        # tmp

    # Save alpha and beta
    movapd  %xmm0, -80(%rsp)  # alpha
    movapd  %xmm1, -88(%rsp)  # beta

    # Loop over rows i = 0 to n-1
    xorl    %eax, %eax        # i = 0

.Louter:
    # Compute dot product of A row i with x
    xorpd   %xmm2, %xmm2      # sum_ax
    movq    %r12, %rdx
    imulq   %rax, %rdx        # i * n
    leaq    (%r13,%rdx,8), %r13_base   # base address for A row i (we'll use r13_base, but need to preserve r13)
    # Actually, let's use different registers to avoid clobbering
    movq    %r12, %rdx
    imulq   %rax, %rdx        # i * n
    leaq    (%r13,%rdx,8), %rbx   # &A[i*n]

    xorl    %ecx, %ecx        # j = 0

.Lax_j:
    # addr_A = &A[i*n + j]
    leaq    (%rbx,%rcx,8), %rdx
    movsd   (%rdx), %xmm3

    # addr_x = &x[j]
    leaq    (%r10,%rcx,8), %rdx
    movsd   (%rdx), %xmm4

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lax_j

    # tmp[i] = alpha * sum_ax
    leaq    (%r15,%rax,8), %rdx
    mulsd   -80(%rsp), %xmm2  # alpha * sum_ax
    movsd   %xmm2, (%rdx)

    # Compute dot product of B row i with x
    xorpd   %xmm3, %xmm3      # sum_bx
    movq    %r12, %rdx
    imulq   %rax, %rdx        # i * n
    leaq    (%r14,%rdx,8), %rbx   # &B[i*n]

    xorl    %ecx, %ecx        # j = 0

.Lbx_j:
    # addr_B = &B[i*n + j]
    leaq    (%rbx,%rcx,8), %rdx
    movsd   (%rdx), %xmm4

    # addr_x = &x[j]
    leaq    (%r10,%rcx,8), %rdx
    movsd   (%rdx), %xmm5

    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3

    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lbx_j

    # y[i] = tmp[i] + beta * sum_bx
    leaq    (%r15,%rax,8), %rdx
    movsd   (%rdx), %xmm2     # load tmp[i]
    mulsd   -88(%rsp), %xmm3  # beta * sum_bx
    addsd   %xmm3, %xmm2

    # store to y[i]
    leaq    (%r11,%rax,8), %rdx
    movsd   %xmm2, (%rdx)

    incq    %rax
    cmpq    %r12, %rax
    jl      .Louter

.Ldone:
    # Restore callee-saved SSE registers
    movaps  -64(%rsp), %xmm6
    movaps  -72(%rsp), %xmm7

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
