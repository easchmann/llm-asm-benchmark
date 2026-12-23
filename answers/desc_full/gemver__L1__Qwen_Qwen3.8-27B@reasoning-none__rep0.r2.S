    .file   "gemver.S"
    .globl  gemver
    .type   gemver, @function
    .text
    .align 16
    .p2align 4
gemver:
    # System V ABI:
    # %rdi=n, %xmm0=alpha, %xmm1=beta, %rsi=A, %rdx=u1, %rcx=v1, %r8=u2, %r9=v2
    # [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z

    pushq   %rbp
    movq    %rsp, %rbp
    subq    $16, %rsp

    # Save all parameters
    movq    %rdi, 24(%rbp)      # n
    movsd   %xmm0, 32(%rbp)     # alpha
    movsd   %xmm1, 40(%rbp)     # beta
    movq    %rsi, 48(%rbp)      # A
    movq    %rdx, 56(%rbp)      # u1
    movq    %rcx, 64(%rbp)      # v1
    movq    %r8, 72(%rbp)       # u2
    movq    %r9, 80(%rbp)       # v2
    movq    16(%rbp), 88(%rbp)  # w
    movq    24(%rbp), 96(%rbp)  # x
    movq    32(%rbp), 104(%rbp) # y
    movq    40(%rbp), 112(%rbp) # z

    # Load into callee-saved registers
    movq    24(%rbp), %r12      # n
    movq    48(%rbp), %r13      # A
    movq    56(%rbp), %r14      # u1
    movq    64(%rbp), %r15      # v1
    movq    72(%rbp), %rbx      # u2

    # Step 1: Update A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorq    %rax, %rax           # i
.Lstep1_i:
    cmpq    %r12, %rax
    jge     .Lstep2_start

    movsd   (%r14, %rax, 8), %xmm0   # u1[i]
    movsd   (%rbx, %rax, 8), %xmm1   # u2[i]

    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    (%r13, %rcx, 8), %rcx    # &A[i*n]

    movq    80(%rbp), %r9            # v2

    xorq    %rdx, %rdx               # j
.Lstep1_j:
    cmpq    %r12, %rdx
    jge     .Lstep1_i_next

    movsd   (%r15, %rdx, 8), %xmm2   # v1[j]
    movsd   (%r9, %rdx, 8), %xmm3    # v2[j]
    mulsd   %xmm2, %xmm0             # u1[i]*v1[j]
    mulsd   %xmm3, %xmm1             # u2[i]*v2[j]
    addsd   %xmm1, %xmm0

    movsd   (%rcx, %rdx, 8), %xmm4
    addsd   %xmm0, %xmm4
    movsd   %xmm4, (%rcx, %rdx, 8)

    incq    %rdx
    jmp     .Lstep1_j

.Lstep1_i_next:
    incq    %rax
    jmp     .Lstep1_i

.Lstep2_start:
    # Step 2: x[i] += beta * dot(A[:,i], y)
    movq    96(%rbp), %r9            # x
    movq    104(%rbp), %r8           # y
    movsd   40(%rbp), %xmm5          # beta

    xorq    %rax, %rax               # i
.Lstep2_i:
    cmpq    %r12, %rax
    jge     .Lstep3_start

    xorpd   %xmm0, %xmm0             # accumulator
    xorq    %rdx, %rdx               # j
.Lstep2_j:
    cmpq    %r12, %rdx
    jge     .Lstep2_i_next

    movq    %rdx, %rcx
    imulq   %r12, %rcx
    leaq    (%r13, %rcx, 8), %rcx
    addq    %rax, %rcx               # A[j*n + i]

    movsd   (%rcx), %xmm1            # A[j][i]
    movsd   (%r8, %rdx, 8), %xmm2    # y[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .Lstep2_j

.Lstep2_i_next:
    mulsd   %xmm5, %xmm0
    movsd   (%r9, %rax, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r9, %rax, 8)

    incq    %rax
    jmp     .Lstep2_i

.Lstep3_start:
    # Step 3: x[i] += z[i]
    movq    96(%rbp), %r9            # x
    movq    112(%rbp), %r8           # z
    xorq    %rax, %rax               # i
.Lstep3_i:
    cmpq    %r12, %rax
    jge     .Lstep4_start

    movsd   (%r9, %rax, 8), %xmm0
    movsd   (%r8, %rax, 8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r9, %rax, 8)

    incq    %rax
    jmp     .Lstep3_i

.Lstep4_start:
    # Step 4: w[i] += alpha * dot(A[i,:], x)
    movq    88(%rbp), %r9            # w
    movq    96(%rbp), %r8            # x
    movsd   32(%rbp), %xmm5          # alpha

    xorq    %rax, %rax               # i
.Lstep4_i:
    cmpq    %r12, %rax
    jge     .Ldone

    xorpd   %xmm0, %xmm0             # accumulator

    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    (%r13, %rcx, 8), %rcx    # &A[i*n]

    xorq    %rdx, %rdx               # j
.Lstep4_j:
    cmpq    %r12, %rdx
    jge     .Lstep4_i_next

    movsd   (%rcx, %rdx, 8), %xmm1   # A[i][j]
    movsd   (%r8, %rdx, 8), %xmm2    # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rdx
    jmp     .Lstep4_j

.Lstep4_i_next:
    mulsd   %xmm5, %xmm0
    movsd   (%r9, %rax, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r9, %rax, 8)

    incq    %rax
    jmp     .Lstep4_i

.Ldone:
    addq    $16, %rsp
    popq    %rbp
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
