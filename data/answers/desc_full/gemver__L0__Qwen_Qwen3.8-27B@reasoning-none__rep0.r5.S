    .globl gemver
    .text
    .type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10

    # System V ABI:
    # rdi = n
    # rsi = alpha (double in xmm0)
    # rdx = beta  (double in xmm1)
    # rcx = A
    # r8  = u1
    # r9  = v1
    # [rsp+8]  = u2
    # [rsp+16] = v2
    # [rsp+24] = w
    # [rsp+32] = x
    # [rsp+40] = y
    # [rsp+48] = z

    movq    %rdi, %r15    # n

    # Load alpha and beta from XMM registers (System V passes doubles in xmm0, xmm1)
    movsd   %xmm0, %xmm10  # alpha
    movsd   %xmm1, %xmm11  # beta

    movq    %rcx, %r12    # A
    movq    %r8,  %r13    # u1
    movq    %r9,  %r14    # v1

    # Stack arguments (after rbp is set up)
    movq    8(%rbp), %rbx   # u2
    movq    16(%rbp), %r11  # v2
    movq    24(%rbp), %r10  # w
    movq    32(%rbp), %r9   # x
    movq    40(%rbp), %rcx  # y
    movq    48(%rbp), %r8   # z

    testq   %r15, %r15
    jle     .Lphase2

    # Phase 1: A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
    movq    $0, %rax

.Lp1_i:
    cmpq    %r15, %rax
    jge     .Lphase2

    # Load u1[i] and u2[i]
    leaq    (%r13, %rax, 8), %rdx   # u1 + i*8
    leaq    (%rbx, %rax, 8), %r11   # u2 + i*8
    movsd   (%rdx), %xmm12          # u1[i]
    movsd   (%r11), %xmm13          # u2[i]

    # row pointer: A + i*n*8
    movq    %rax, %rdx
    imulq   %r15, %rdx
    leaq    (%r12, %rdx, 8), %rdx

    movq    $0, %r11

.Lp1_j:
    cmpq    %r15, %r11
    jge     .Lp1_i_done

    # v1[j]
    leaq    (%r14, %r11, 8), %rcx   # v1 + j*8
    movsd   (%rcx), %xmm14          # v1[j]

    # v2[j]
    leaq    (%r8, %r11, 8), %rcx    # v2 + j*8
    movsd   (%rcx), %xmm15          # v2[j]

    mulsd   %xmm12, %xmm14          # u1[i]*v1[j]
    mulsd   %xmm13, %xmm15          # u2[i]*v2[j]
    addsd   %xmm15, %xmm14          # sum

    # A[i*n + j]
    leaq    (%rdx, %r11, 8), %rcx   # A[i*n + j]
    movsd   (%rcx), %xmm15          # load A[i,j]
    addsd   %xmm14, %xmm15          # A[i,j] + (u1[i]*v1[j] + u2[i]*v2[j])
    movsd   %xmm15, (%rcx)          # store back

    addq    $1, %r11
    jmp     .Lp1_j

.Lp1_i_done:
    addq    $1, %rax
    jmp     .Lp1_i

    # Phase 2: x[i] += beta * sum_j A[j*n+i] * y[j]
.Lphase2:
    movq    $0, %rax

.Lp2_i:
    cmpq    %r15, %rax
    jge     .Lphase3

    xorpd   %xmm12, %xmm12
    movq    $0, %rdx

.Lp2_j:
    cmpq    %r15, %rdx
    jge     .Lp2_i_done

    # A[j*n + i]
    movq    %rdx, %r9
    imulq   %r15, %r9
    addq    %rax, %r9
    leaq    (%r12, %r9, 8), %r9

    # y[j]
    leaq    (%rcx, %rdx, 8), %rcx

    movsd   (%r9), %xmm13           # A[j*n+i]
    movsd   (%rcx), %xmm14          # y[j]
    mulsd   %xmm14, %xmm13          # A[j*n+i] * y[j]
    addsd   %xmm13, %xmm12          # accumulate

    addq    $1, %rdx
    jmp     .Lp2_j

.Lp2_i_done:
    mulsd   %xmm11, %xmm12          # beta * sum
    leaq    (%r9, %rax, 8), %rcx    # x + i*8
    movsd   (%rcx), %xmm13
    addsd   %xmm12, %xmm13
    movsd   %xmm13, (%rcx)

    addq    $1, %rax
    jmp     .Lp2_i

    # Phase 3: x[i] += z[i]
.Lphase3:
    movq    $0, %rax

.Lp3_i:
    cmpq    %r15, %rax
    jge     .Lphase4

    leaq    (%r9, %rax, 8), %rcx    # x + i*8
    leaq    (%r8, %rax, 8), %r10    # z + i*8
    movsd   (%r10), %xmm12
    movsd   (%rcx), %xmm13
    addsd   %xmm12, %xmm13
    movsd   %xmm13, (%rcx)

    addq    $1, %rax
    jmp     .Lp3_i

    # Phase 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
.Lphase4:
    movq    $0, %rax

.Lp4_i:
    cmpq    %r15, %rax
    jge     .Ldone

    xorpd   %xmm12, %xmm12
    movq    %rax, %r8
    imulq   %r15, %r8
    leaq    (%r12, %r8, 8), %r8     # A + i*n*8

    movq    $0, %rdx

.Lp4_j:
    cmpq    %r15, %rdx
    jge     .Lp4_i_done

    leaq    (%r8, %rdx, 8), %rcx    # A[i*n + j]
    leaq    (%r9, %rdx, 8), %r11    # x + j*8

    movsd   (%rcx), %xmm13          # A[i*n+j]
    movsd   (%r11), %xmm14          # x[j]
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12

    addq    $1, %rdx
    jmp     .Lp4_j

.Lp4_i_done:
    mulsd   %xmm10, %xmm12          # alpha * sum
    leaq    (%r10, %rax, 8), %rcx   # w + i*8
    movsd   (%rcx), %xmm13
    addsd   %xmm12, %xmm13
    movsd   %xmm13, (%rcx)

    addq    $1, %rax
    jmp     .Lp4_i

.Ldone:
    addq    $56, %rsp
    popq    %rbp
    ret
    .size gemver, .-gemver
