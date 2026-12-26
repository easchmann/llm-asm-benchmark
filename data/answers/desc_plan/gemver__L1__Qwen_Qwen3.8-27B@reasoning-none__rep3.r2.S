    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2,
#             const double *v2, double *w, double *x,
#             const double *y, const double *z)
#
# System V calling convention (x86-64):
# %rdi = n
# %rsi = alpha (double)
# %rdx = beta  (double)
# %rcx = A
# %r8  = u1
# %r9  = v1
# [rsp+0]  = u2
# [rsp+8]  = v2
# [rsp+16] = w
# [rsp+24] = x
# [rsp+32] = y
# [rsp+40] = z

gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp

    # Save all arguments to callee-saved or local registers
    movq    %rdi, %rbp        # n
    movq    %rcx, %rbx        # A
    movq    %r8,  %r12        # u1
    movq    %r9,  %r13        # v1
    movq    64(%rsp), %r14    # u2
    movq    72(%rsp), %r15    # v2
    movq    80(%rsp), %r10    # w
    movq    88(%rsp), %r11    # x
    movq    96(%rsp), %r9     # y
    movq    104(%rsp), %r8    # z

    # Load alpha and beta from %rsi and %rdx (they contain the doubles)
    movsd   %rsi, %xmm0       # alpha
    movsd   %rdx, %xmm1       # beta

    cmpq    $0, %rbp
    je      .Lend

    # ============================================
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================
    xorl    %eax, %eax        # i = 0
.Lphase1_i:
    cmpq    %rbp, %rax
    jge     .Lphase2

    # Load and broadcast u1[i] and u2[i]
    vbroadcastsd  (%r12,%rax,8), %ymm2
    vbroadcastsd  (%r14,%rax,8), %ymm3

    # Row pointer for A: A + i*n*8
    movq    %rax, %rdx
    imulq   %rbp, %rdx
    leaq    (%rbx,%rdx,8), %r10   # temp row pointer (overwrites w? No, r10 is w)

    # Actually r10 holds w. Let me use a different register.
    # Let me use %rax for the row offset calculation and store row pointer in a register not in use.
    # Available: %rax (i), %rcx, %rdx
    # Let me use %rcx for the row pointer.
    movq    %rax, %rcx
    imulq   %rbp, %rcx
    leaq    (%rbx,%rcx,8), %rcx   # rcx = A + i*n*8

    xorl    %edx, %edx            # j = 0
.Lphase1_j:
    cmpq    %rbp, %rdx
    jge     .Lphase1_next_i

    vmovupd (%r13,%rdx,8), %ymm4   # v1[j..j+7]
    vmovupd (%r15,%rdx,8), %ymm5   # v2[j..j+7]

    vmulpd  %ymm4, %ymm2, %ymm6   # u1[i] * v1[j..]
    vmulpd  %ymm5, %ymm3, %ymm7   # u2[i] * v2[j..]
    vaddpd  %ymm6, %ymm7, %ymm7   # sum

    vmovupd (%rcx,%rdx,8), %ymm8  # A[i][j..j+7]
    vaddpd  %ymm7, %ymm8, %ymm8
    vmovupd %ymm8, (%rcx,%rdx,8)

    addq    $8, %rdx
    jmp     .Lphase1_j

.Lphase1_next_i:
    addq    $1, %rax
    jmp     .Lphase1_i

    # ============================================
    # Phase 2: x[i] += beta * sum_j A[j][i]*y[j]
    # ============================================
    # For each i, compute dot product of column i of A with y
    # Column i elements: A[0*n+i], A[1*n+i], ..., A[(n-1)*n+i]
    # x[i] += beta * dot_product
.Lphase2:
    xorl    %eax, %eax            # i = 0
.Lphase2_i:
    cmpq    %rbp, %rax
    jge     .Lphase3

    xorpd   %xmm2, %xmm2          # accumulator s = 0
    xorl    %ecx, %ecx            # j = 0
.Lphase2_j:
    cmpq    %rbp, %rcx
    jge     .Lphase2_dot_done

    # A[j*n + i] = A_base + j*n*8 + i*8
    movq    %rcx, %rdx
    imulq   %rbp, %rdx
    leaq    (%rbx,%rdx,8), %r8
    addq    %rax, %r8             # r8 = A + j*n*8 + i*8

    movsd   (%r8), %xmm3
    mulsd   (%r9,%rcx,8), %xmm3   # * y[j]
    addsd   %xmm3, %xmm2

    addq    $1, %rcx
    jmp     .Lphase2_j

.Lphase2_dot_done:
    # x[i] += beta * s
    mulsd   %xmm1, %xmm2          # beta * s
    addsd   %xmm2, (%r11,%rax,8)  # x[i] += ...

    addq    $1, %rax
    jmp     .Lphase2_i

    # ============================================
    # Phase 3: x[i] += z[i]
    # ============================================
.Lphase3:
    xorl    %eax, %eax
.Lphase3_loop:
    cmpq    %rbp, %rax
    jge     .Lphase4

    addsd   (%r8,%rax,8), (%r11,%rax,8)   # x[i] += z[i]
    addq    $1, %rax
    jmp     .Lphase3_loop

    # ============================================
    # Phase 4: w[i] += alpha * sum_j A[i][j]*x[j]
    # ============================================
.Lphase4:
    xorl    %eax, %eax            # i = 0
.Lphase4_i:
    cmpq    %rbp, %rax
    jge     .Lend

    xorpd   %xmm2, %xmm2          # accumulator s = 0
    xorl    %ecx, %ecx            # j = 0

    # Row pointer: A + i*n*8
    movq    %rax, %rdx
    imulq   %rbp, %rdx
    leaq    (%rbx,%rdx,8), %r8

.Lphase4_j:
    cmpq    %rbp, %rcx
    jge     .Lphase4_dot_done

    movsd   (%r8,%rcx,8), %xmm3   # A[i][j]
    mulsd   (%r11,%rcx,8), %xmm3  # * x[j]
    addsd   %xmm3, %xmm2

    addq    $1, %rcx
    jmp     .Lphase4_j

.Lphase4_dot_done:
    mulsd   %xmm0, %xmm2          # alpha * s
    addsd   %xmm2, (%r10,%rax,8)  # w[i] += ...

    addq    $1, %rax
    jmp     .Lphase4_i

.Lend:
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gemver, .-gemver
