    .text
    .globl gemver
    .type gemver, @function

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

    # Arguments:
    # %rdi = n
    # %rsi = alpha
    # %rdx = beta
    # %rcx = A
    # %r8  = u1
    # %r9  = v1
    # stack: u2, v2, w, x, y, z

    # Save alpha and beta to stack (they're in %rsi and %rdx)
    subq    $16, %rsp
    movsd   %xmm0, (%rsp)        # alpha
    movsd   %xmm1, 8(%rsp)       # beta

    # Load parameters from stack
    # After subq $16, %rsp:
    # (%rsp) = alpha
    # 8(%rsp) = beta
    # 16(%rsp) = u2
    # 24(%rsp) = v2
    # 32(%rsp) = w
    # 40(%rsp) = x
    # 48(%rsp) = y
    # 56(%rsp) = z

    movq    %rdi, %r15          # n
    movq    %rcx, %r12          # A
    movq    %r8, %r13           # u1
    movq    %r9, %r14           # v1
    movq    16(%rsp), %rbx      # u2
    movq    24(%rsp), %r11      # v2
    movq    32(%rsp), %r10      # w
    # x, y, z
    movq    40(%rsp), %rax
    # Need to save x, y, z somewhere. Let's use memory or additional registers.
    # We can't use more callee-saved without saving. Let's load them as needed.

    # Phase 1: A[i][j] += u1[i] * v1[j] + u2[i] * v2[j]
    # A is row-major, so A[i*n + j]
    xorl    %ecx, %ecx
.p1_i_loop:
    cmpq    %r15, %rcx
    jge     .p1_done
    # Load u1[i] and u2[i]
    movsd   (%r13,%rcx,8), %xmm0   # u1[i]
    movsd   (%rbx,%rcx,8), %xmm1   # u2[i]
    # Compute base of row i in A
    movq    %rcx, %rax
    imulq   %r15, %rax
    leaq    (%r12,%rax,8), %rax    # &A[i][0]
    xorl    %esi, %esi
.p1_j_loop:
    cmpq    %r15, %rsi
    jge     .p1_i_next
    # Load v1[j] and v2[j]
    movsd   (%r14,%rsi,8), %xmm2   # v1[j]
    movsd   (%r11,%rsi,8), %xmm3   # v2[j]
    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    mulsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3           # %xmm3 = u1[i]*v1[j] + u2[i]*v2[j]
    # A[i][j] += %xmm3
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
    # Load beta
    movsd   8(%rsp), %xmm1
    # Load y pointer: 48(%rsp)
    xorl    %ecx, %ecx
.p2_loop:
    cmpq    %r15, %rcx
    jge     .p2_done
    # sum = 0
    xorpd   %xmm2, %xmm2
    movq    48(%rsp), %r8          # y
    xorl    %edx, %edx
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
    movq    40(%rsp), %r10         # x
    mulsd   %xmm1, %xmm2
    movsd   (%r10,%rcx,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r10,%rcx,8)
    incq    %rcx
    jmp     .p2_loop
.p2_done:

    # Phase 3: x[i] += z[i]
    # z is at 56(%rsp)
    xorl    %ecx, %ecx
.p3_loop:
    cmpq    %r15, %rcx
    jge     .p3_done
    movq    40(%rsp), %r10         # x
    movq    56(%rsp), %r11         # z
    movsd   (%r11,%rcx,8), %xmm0
    movsd   (%r10,%rcx,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r10,%rcx,8)
    incq    %rcx
    jmp     .p3_loop
.p3_done:

    # Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # Load alpha
    movsd   (%rsp), %xmm1
    xorl    %ecx, %ecx
.p4_loop:
    cmpq    %r15, %rcx
    jge     .p4_done
    # sum = 0
    xorpd   %xmm2, %xmm2
    # A row i starts at A[i*n]
    movq    %rcx, %rax
    imulq   %r15, %rax
    leaq    (%r12,%rax,8), %rax    # &A[i][0]
    movq    40(%rsp), %r10         # x
    xorl    %edx, %edx
.p4_j_loop:
    cmpq    %r15, %rdx
    jge     .p4_j_done
    movsd   (%rax,%rdx,8), %xmm3   # A[i][j]
    movsd   (%r10,%rdx,8), %xmm4   # x[j]
    mulsd   %xmm3, %xmm4
    addsd   %xmm4, %xmm2
    incq    %rdx
    jmp     .p4_j_loop
.p4_j_done:
    # w[i] += alpha * sum
    movq    32(%rsp), %r8          # w
    mulsd   %xmm1, %xmm2
    movsd   (%r8,%rcx,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r8,%rcx,8)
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
