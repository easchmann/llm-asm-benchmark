    .file   "gemver.S"
    .text
    .globl gemver
    .type gemver, @function

# System V calling convention for gemver(long n, double alpha, double beta,
#   double *A, const double *u1, const double *v1, const double *u2,
#   const double *v2, double *w, double *x, const double *y, const double *z)
#
# rdi = n
# xmm0 = alpha
# xmm1 = beta
# rdx = A
# rcx = u1
# r8  = v1
# r9  = u2
# r10 = v2
# r11 = w
# [rsp+0]  = x
# [rsp+8]  = y
# [rsp+16] = z

gemver:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rcx
    pushq   %rdx
    pushq   %rsi
    pushq   %rdi

    # Save arguments to callee-saved registers
    movq    %rdi, %r12      # n
    movq    %rdx, %r13      # A
    movq    %rcx, %r14      # u1
    movq    %r8,  %r15      # v1
    movq    %r9,  %r11      # u2
    movq    %r10, %r10      # v2 (keep as is, r10 is callee-saved)
    movq    %r11, %r11      # w (keep as is)

    # Load x, y, z from stack
    # After 13 pushes, the original stack args are at:
    # [rsp+0]  = x
    # [rsp+8]  = y
    # [rsp+16] = z
    movq    (%rsp), %rbx        # x
    movq    8(%rsp), %rsi       # y
    movq    16(%rsp), %rdi      # z

    # Save alpha and beta
    movapd  %xmm0, %xmm6    # alpha
    movapd  %xmm1, %xmm7    # beta

    # ============================================================
    # Phase 1: A += outer(u1, v1) + outer(u2, v2)
    # A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================

    cmpq    $0, %r12
    jle     .Lphase1_done

    xorl    %eax, %eax              # i = 0

.Lphase1_outer:
    # i = %eax (zero-extended to rax for addressing)
    # Load u1[i] and u2[i]
    movsd   (%r14,%rax,8), %xmm0    # u1[i]
    movsd   (%r11,%rax,8), %xmm1    # u2[i]

    # Compute row pointer: A + i*n
    movq    %rax, %rcx
    mulq    %r12, %rcx
    leaq    (%r13,%rcx,8), %r8      # &A[i*n]

    # Inner loop over j
    xorl    %edx, %edx              # j = 0

.Lphase1_inner:
    movsd   (%r15,%rdx,8), %xmm2    # v1[j]
    movsd   (%r10,%rdx,8), %xmm3    # v2[j]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    movsd   %xmm0, %xmm4
    mulsd   %xmm2, %xmm4            # u1[i]*v1[j]
    movsd   %xmm1, %xmm5
    mulsd   %xmm3, %xmm5            # u2[i]*v2[j]
    addsd   %xmm5, %xmm4            # sum

    addsd   %xmm4, (%r8,%rdx,8)

    incq    %rdx
    cmpq    %r12, %rdx
    jne     .Lphase1_inner

    incq    %rax
    cmpq    %r12, %rax
    jne     .Lphase1_outer

.Lphase1_done:

    # ============================================================
    # Phase 2: x += beta * (A^T @ y) + z
    # x[i] += beta * sum_{j=0}^{n-1} A[j*n + i] * y[j] + z[i]
    # ============================================================

    cmpq    $0, %r12
    jle     .Lphase2_done

    xorl    %eax, %eax              # i = 0

.Lphase2_outer:
    # i = %eax
    pxor    %xmm0, %xmm0            # accumulator
    xorl    %ecx, %ecx              # j = 0

.Lphase2_inner:
    # Compute address of A[j*n + i] = A + (j*n + i)
    movq    %rcx, %rdx
    mulq    %r12, %rdx
    addq    %rax, %rdx
    leaq    (%r13,%rdx,8), %r8

    movsd   (%rsi,%rcx,8), %xmm1    # y[j]
    movsd   (%r8), %xmm2            # A[j*n+i]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    incq    %rcx
    cmpq    %r12, %rcx
    jne     .Lphase2_inner

    # xmm0 = sum A[j*n+i]*y[j]
    mulsd   %xmm7, %xmm0            # beta * sum
    movsd   (%rbx,%rax,8), %xmm1    # x[i]
    addsd   %xmm0, %xmm1
    movsd   (%rdi,%rax,8), %xmm0    # z[i]
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rbx,%rax,8)

    incq    %rax
    cmpq    %r12, %rax
    jne     .Lphase2_outer

.Lphase2_done:

    # ============================================================
    # Phase 3: w += alpha * (A @ x)
    # w[i] += alpha * sum_{j=0}^{n-1} A[i*n + j] * x[j]
    # ============================================================

    cmpq    $0, %r12
    jle     .Lphase3_done

    xorl    %eax, %eax              # i = 0

.Lphase3_outer:
    # i = %eax
    # Row pointer: A + i*n
    movq    %rax, %rcx
    mulq    %r12, %rcx
    leaq    (%r13,%rcx,8), %r8

    pxor    %xmm0, %xmm0            # accumulator
    xorl    %edx, %edx              # j = 0

.Lphase3_inner:
    movsd   (%r8,%rdx,8), %xmm1     # A[i*n+j]
    movsd   (%rbx,%rdx,8), %xmm2    # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    cmpq    %r12, %rdx
    jne     .Lphase3_inner

    # xmm0 = sum A[i*n+j]*x[j]
    mulsd   %xmm6, %xmm0            # alpha * sum
    movsd   (%r11,%rax,8), %xmm1    # w[i]
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r11,%rax,8)

    incq    %rax
    cmpq    %r12, %rax
    jne     .Lphase3_outer

.Lphase3_done:

    # Epilogue
    popq    %rdi
    popq    %rsi
    popq    %rdx
    popq    %rcx
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
