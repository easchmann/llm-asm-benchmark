    .globl gemver
    .text
    .type gemver, @function

gemver:
    # Arguments (System V AMD64 ABI):
    # %rdi = n
    # %rsi = alpha (lower 64 bits)
    # %rdx = beta  (lower 64 bits)
    # %rcx = A
    # %r8  = u1
    # %r9  = v1
    # stack: u2, v2, w, x, y, z

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    subq    $8, %rsp              # align stack to 16 bytes

    # Load arguments
    movq    %rdi, %r15            # n
    movq    %rsi, %xmm10          # alpha (64-bit move from GPR to XMM)
    movq    %rdx, %xmm11          # beta  (64-bit move from GPR to XMM)
    movq    %rcx, %r12            # A
    movq    %r8,  %r13            # u1
    movq    %r9,  %r14            # v1

    movq    8(%rbp), %rbx         # u2
    movq    16(%rbp), %r11        # v2 (r11 is caller-saved but we're in our function)
    movq    24(%rbp), %r10        # w
    movq    32(%rbp), %rsi        # x
    movq    40(%rbp), %r8         # y
    movq    48(%rbp), %r9         # z

    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    testq   %r15, %r15
    jle     .Lphase2

    movq    $0, %rax              # i = 0

.Lphase1_i:
    cmpq    %r15, %rax
    jge     .Lphase2

    # Load u1[i] and u2[i]
    leaq    (%r13, %rax, 8), %rdx   # &u1[i]
    leaq    (%rbx, %rax, 8), %rcx   # &u2[i]
    movsd   (%rdx), %xmm12          # u1[i]
    movsd   (%rcx), %xmm13          # u2[i]

    # Compute row pointer: A + i*n
    movq    %rax, %r8
    imulq   %r15, %r8               # r8 = i * n
    leaq    (%r12, %r8, 8), %r8     # r8 = &A[i*n]

    # j loop
    movq    $0, %rdx                # j = 0

.Lphase1_j:
    cmpq    %r15, %rdx
    jge     .Lphase1_i_done

    # term = u1[i]*v1[j] + u2[i]*v2[j]
    leaq    (%r14, %rdx, 8), %rcx   # &v1[j]
    leaq    (%r11, %rdx, 8), %r9    # &v2[j]
    movsd   (%rcx), %xmm14          # v1[j]
    movsd   (%r9),  %xmm15          # v2[j]
    mulsd   %xmm12, %xmm14          # u1[i] * v1[j]
    mulsd   %xmm13, %xmm15          # u2[i] * v2[j]
    addsd   %xmm15, %xmm14          # sum

    # A[i*n + j] += term
    leaq    (%r8, %rdx, 8), %rcx    # &A[i*n+j]
    movsd   (%rcx), %xmm15
    addsd   %xmm14, %xmm15
    movsd   %xmm15, (%rcx)

    addq    $1, %rdx
    jmp     .Lphase1_j

.Lphase1_i_done:
    addq    $1, %rax
    jmp     .Lphase1_i

.Lphase2:
    # Phase 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    movq    $0, %rax                # i = 0

.Lphase2_i:
    cmpq    %r15, %rax
    jge     .Lphase3

    # temp = 0.0
    xorpd   %xmm12, %xmm12

    # j loop
    movq    $0, %rdx                # j = 0

.Lphase2_j:
    cmpq    %r15, %rdx
    jge     .Lphase2_i_done

    # A[j*n + i]
    movq    %rdx, %r9
    imulq   %r15, %r9               # r9 = j * n
    addq    %rax, %r9               # r9 = j*n + i
    leaq    (%r12, %r9, 8), %r9     # &A[j*n+i]

    leaq    (%r8, %rdx, 8), %rcx    # &y[j]

    movsd   (%r9),  %xmm13
    movsd   (%rcx), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12

    addq    $1, %rdx
    jmp     .Lphase2_j

.Lphase2_i_done:
    # x[i] += beta * temp
    mulsd   %xmm11, %xmm12          # beta * temp
    leaq    (%rsi, %rax, 8), %rcx   # &x[i]
    movsd   (%rcx), %xmm13
    addsd   %xmm12, %xmm13
    movsd   %xmm13, (%rcx)

    addq    $1, %rax
    jmp     .Lphase2_i

.Lphase3:
    # Phase 3: x[i] += z[i]
    movq    $0, %rax                # i = 0

.Lphase3_i:
    cmpq    %r15, %rax
    jge     .Lphase4

    leaq    (%rsi, %rax, 8), %rcx   # &x[i]
    leaq    (%r9, %rax, 8), %r8     # &z[i]
    movsd   (%r8),  %xmm12
    movsd   (%rcx), %xmm13
    addsd   %xmm12, %xmm13
    movsd   %xmm13, (%rcx)

    addq    $1, %rax
    jmp     .Lphase3_i

.Lphase4:
    # Phase 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    movq    $0, %rax                # i = 0

.Lphase4_i:
    cmpq    %r15, %rax
    jge     .Ldone

    xorpd   %xmm12, %xmm12

    # Compute row pointer: A + i*n
    movq    %rax, %r8
    imulq   %r15, %r8               # r8 = i * n
    leaq    (%r12, %r8, 8), %r8     # r8 = &A[i*n]

    movq    $0, %rdx                # j = 0

.Lphase4_j:
    cmpq    %r15, %rdx
    jge     .Lphase4_i_done

    leaq    (%r8, %rdx, 8), %rcx    # &A[i*n+j]
    leaq    (%rsi, %rdx, 8), %r9    # &x[j]

    movsd   (%rcx), %xmm13
    movsd   (%r9),  %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12

    addq    $1, %rdx
    jmp     .Lphase4_j

.Lphase4_i_done:
    mulsd   %xmm10, %xmm12          # alpha * temp
    leaq    (%r10, %rax, 8), %rcx   # &w[i]
    movsd   (%rcx), %xmm13
    addsd   %xmm12, %xmm13
    movsd   %xmm13, (%rcx)

    addq    $1, %rax
    jmp     .Lphase4_i

.Ldone:
    addq    $8, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size gemver, .-gemver
