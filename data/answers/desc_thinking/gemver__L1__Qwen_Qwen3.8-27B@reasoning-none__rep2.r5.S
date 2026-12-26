    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# System V x86-64 calling convention:
#   %rdi = n
#   %rsi = alpha
#   %rdx = beta
#   %rcx = A
#   %r8  = u1
#   %r9  = v1
#   (%rsp+8)  = u2
#   (%rsp+16) = v2
#   (%rsp+24) = w
#   (%rsp+32) = x
#   (%rsp+40) = y
#   (%rsp+48) = z

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Save parameters to callee-saved registers
    movq    %rdi, %r15          # n
    # alpha is in %rsi (xmm0), beta is in %rdx (xmm1)
    movq    %rcx, %r12          # A
    movq    %r8, %r13           # u1
    movq    %r9, %r14           # v1
    # Load u2, v2, w, x, y, z from stack
    # Need to be careful: after prologue, %rsp points to saved r11
    # The stack args are at:
    #   (%rbp+8+8)  = u2   (since push rbp, then 7 pushes = 7*8=56 bytes)
    # Actually let's use %rbp-relative addressing
    # %rbp = old rsp
    # (%rbp+8)  = u2
    # (%rbp+16) = v2
    # (%rbp+24) = w
    # (%rbp+32) = x
    # (%rbp+40) = y
    # (%rbp+48) = z
    movq    8(%rbp), %rbx       # u2
    movq    16(%rbp), %r11      # v2
    movq    24(%rbp), %r10      # w
    movq    32(%rbp), %rax      # x (will save to a register)
    movq    40(%rbp), %r8       # y
    movq    48(%rbp), %r9       # z

    # Keep alpha in xmm0 and beta in xmm1
    # We need to preserve these across the function. Let's save them to memory
    subq    $16, %rsp
    movsd   %xmm0, (%rsp)       # alpha
    movsd   %xmm1, 8(%rsp)      # beta

    # Phase 1: A[i][j] += u1[i] * v1[j] + u2[i] * v2[j]
    # for i in [0, n), j in [0, n)
    xorl    %ecx, %ecx          # i = 0
.p1_i_loop:
    cmpq    %r15, %rcx
    jge     .p1_done
    # Load u1[i] and u2[i]
    movsd   (%r13,%rcx,8), %xmm0   # u1[i]
    movsd   (%rbx,%rcx,8), %xmm1   # u2[i]
    # Compute base of row i in A: &A[i*n]
    movq    %rcx, %rax
    imulq   %r15, %rax
    leaq    (%r12,%rax,8), %rax    # &A[i][0]
    xorl    %esi, %esi             # j = 0
.p1_j_loop:
    cmpq    %r15, %rsi
    jge     .p1_i_next
    # Load v1[j] and v2[j]
    movsd   (%r14,%rsi,8), %xmm2   # v1[j]
    movsd   (%r11,%rsi,8), %xmm3   # v2[j]
    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    mulsd   %xmm0, %xmm2           # xmm2 = u1[i]*v1[j]
    mulsd   %xmm1, %xmm3           # xmm3 = u2[i]*v2[j]
    addsd   %xmm2, %xmm3           # xmm3 = sum
    # A[i][j] += xmm3
    movsd   (%rax,%rsi,8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rax,%rsi,8)
    incq    %rsi
    jmp     .p1_j_loop
.p1_i_next:
    incq    %rcx
    jmp     .p1_i_loop
.p1_done:

    # Phase 2: x[i] += beta * sum_j A[j][i] * y[j]
    # for i in [0, n)
    movsd   8(%rsp), %xmm1         # beta
    xorl    %ecx, %ecx             # i = 0
.p2_loop:
    cmpq    %r15, %rcx
    jge     .p2_done
    # sum = 0
    xorpd   %xmm2, %xmm2
    xorl    %edx, %edx             # j = 0
.p2_j_loop:
    cmpq    %r15, %rdx
    jge     .p2_j_done
    # A[j][i] = A[j*n + i]
    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rcx, %rax
    leaq    (%r12,%rax,8), %rax    # &A[j][i]
    movsd   (%rax), %xmm3
    movsd   (%r8,%rdx,8), %xmm4    # y[j]
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    incq    %rdx
    jmp     .p2_j_loop
.p2_j_done:
    # x[i] += beta * sum
    mulsd   %xmm1, %xmm2
    movsd   (%rax,%rcx,8), %xmm3   # This is wrong! %rax was modified
    # Reload x
    movq    32(%rbp), %rax         # x
    movsd   (%rax,%rcx,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%rax,%rcx,8)
    incq    %rcx
    jmp     .p2_loop
.p2_done:

    # Phase 3: x[i] += z[i]
    # for i in [0, n)
    movq    32(%rbp), %rax         # x
    xorl    %ecx, %ecx             # i = 0
.p3_loop:
    cmpq    %r15, %rcx
    jge     .p3_done
    movsd   (%r9,%rcx,8), %xmm0    # z[i]
    movsd   (%rax,%rcx,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax,%rcx,8)
    incq    %rcx
    jmp     .p3_loop
.p3_done:

    # Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # for i in [0, n)
    movsd   (%rsp), %xmm1          # alpha
    movq    32(%rbp), %rax         # x
    movq    24(%rbp), %r10         # w
    xorl    %ecx, %ecx             # i = 0
.p4_loop:
    cmpq    %r15, %rcx
    jge     .p4_done
    # sum = 0
    xorpd   %xmm2, %xmm2
    # A row i starts at A[i*n]
    movq    %rcx, %rbx
    imulq   %r15, %rbx
    leaq    (%r12,%rbx,8), %rbx    # &A[i][0]
    xorl    %edx, %edx             # j = 0
.p4_j_loop:
    cmpq    %r15, %rdx
    jge     .p4_j_done
    movsd   (%rbx,%rdx,8), %xmm3   # A[i][j]
    movsd   (%rax,%rdx,8), %xmm4   # x[j]
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    incq    %rdx
    jmp     .p4_j_loop
.p4_j_done:
    # w[i] += alpha * sum
    mulsd   %xmm1, %xmm2
    movsd   (%r10,%rcx,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r10,%rcx,8)
    incq    %rcx
    jmp     .p4_loop
.p4_done:

    addq    $16, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
