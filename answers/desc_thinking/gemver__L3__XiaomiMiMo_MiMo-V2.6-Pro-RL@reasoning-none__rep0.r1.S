.text
.globl gemver
.type gemver, @function

gemver:
    # ABI (System V AMD64):
    #   rdi=n, xmm0=alpha, xmm1=beta
    #   rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    # After `pushq %rbp; movq %rsp,%rbp`:
    #   16(%rbp)=w, 24(%rbp)=x, 32(%rbp)=y, 40(%rbp)=z
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    16(%rbp), %r10           # r10 = w
    movq    24(%rbp), %r11           # r11 = x
    movq    32(%rbp), %r12           # r12 = y
    movq    40(%rbp), %r13           # r13 = z

    subq    $64, %rsp
    movq    %rdi,  (%rsp)            # n
    movsd   %xmm0, 8(%rsp)           # alpha
    movsd   %xmm1, 16(%rsp)          # beta
    movq    %rsi, 24(%rsp)           # A
    movq    %rdx, 32(%rsp)           # u1
    movq    %rcx, 40(%rsp)           # v1
    movq    %r8,  48(%rsp)           # u2
    movq    %r9,  56(%rsp)           # v2

    # ---------------- Phase 1 ----------------
    # A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorq    %r14, %r14               # i = 0

.Lp1_i:
    movq    (%rsp), %rbx             # n
    cmpq    %rbx, %r14
    jge     .Lp1_done

    movq    %r14, %r15
    imulq   %rbx, %r15               # r15 = i*n
    movq    24(%rsp), %rcx           # A
    leaq    (%rcx, %r15, 8), %rdi    # rdi = &A[i*n]

    movq    32(%rsp), %r8            # u1
    movsd   (%r8, %r14, 8), %xmm6    # xmm6 = u1[i]
    movq    48(%rsp), %r8            # u2
    movsd   (%r8, %r14, 8), %xmm7    # xmm7 = u2[i]

    vbroadcastsd %xmm6, %ymm2
    vbroadcastsd %xmm7, %ymm3

    xorq    %r15, %r15               # j = 0
    movq    %rbx, %r9
    andq    $-4, %r9                 # vector limit

.Lp1_j_vec:
    cmpq    %r9, %r15
    jge     .Lp1_j_scalar

    movq    40(%rsp), %r8
    vmovupd (%r8, %r15, 8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4      # u1[i]*v1[j..j+3]

    movq    56(%rsp), %r8
    vmovupd (%r8, %r15, 8), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5      # u2[i]*v2[j..j+3]

    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  (%rdi, %r15, 8), %ymm4, %ymm5
    vmovupd %ymm5, (%rdi, %r15, 8)

    addq    $4, %r15
    jmp     .Lp1_j_vec

.Lp1_j_scalar:
    cmpq    %rbx, %r15
    jge     .Lp1_i_next

    movq    40(%rsp), %r8
    movsd   (%r8, %r15, 8), %xmm4    # v1[j]
    movq    56(%rsp), %r8
    movsd   (%r8, %r15, 8), %xmm5    # v2[j]

    mulsd   %xmm6, %xmm4             # u1[i]*v1[j]
    mulsd   %xmm7, %xmm5             # u2[i]*v2[j]
    addsd   %xmm5, %xmm4
    addsd   (%rdi, %r15, 8), %xmm4
    movsd   %xmm4, (%rdi, %r15, 8)

    incq    %r15
    jmp     .Lp1_j_scalar

.Lp1_i_next:
    incq    %r14
    jmp     .Lp1_i

.Lp1_done:

    # ---------------- Phase 2 ----------------
    # x[j] += beta*A[i*n+j]*y[i] ; then x[j] += z[j]
    movsd   16(%rsp), %xmm7          # beta
    xorq    %r14, %r14

.Lp2_i:
    movq    (%rsp), %rbx
    cmpq    %rbx, %r14
    jge     .Lp2_add_z

    movsd   (%r12, %r14, 8), %xmm6   # y[i]
    mulsd   %xmm7, %xmm6             # t = beta*y[i]
    vbroadcastsd %xmm6, %ymm2

    movq    %r14, %r15
    imulq   %rbx, %r15
    movq    24(%rsp), %rcx
    leaq    (%rcx, %r15, 8), %rdi    # rdi = &A[i*n]

    xorq    %r15, %r15
    movq    %rbx, %r9
    andq    $-4, %r9

.Lp2_j_vec:
    cmpq    %r9, %r15
    jge     .Lp2_j_scalar

    vmovupd (%rdi, %r15, 8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r11, %r15, 8), %ymm4, %ymm5
    vmovupd %ymm5, (%r11, %r15, 8)

    addq    $4, %r15
    jmp     .Lp2_j_vec

.Lp2_j_scalar:
    cmpq    %rbx, %r15
    jge     .Lp2_i_next

    movsd   (%rdi, %r15, 8), %xmm4
    mulsd   %xmm6, %xmm4
    addsd   (%r11, %r15, 8), %xmm4
    movsd   %xmm4, (%r11, %r15, 8)

    incq    %r15
    jmp     .Lp2_j_scalar

.Lp2_i_next:
    incq    %r14
    jmp     .Lp2_i

.Lp2_add_z:
    movq    (%rsp), %rbx
    xorq    %r15, %r15
    movq    %rbx, %r9
    andq    $-4, %r9

.Lp2z_vec:
    cmpq    %r9, %r15
    jge     .Lp2z_scalar

    vmovupd (%r11, %r15, 8), %ymm4
    vaddpd  (%r13, %r15, 8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11, %r15, 8)

    addq    $4, %r15
    jmp     .Lp2z_vec

.Lp2z_scalar:
    cmpq    %rbx, %r15
    jge     .Lp2z_done

    movsd   (%r11, %r15, 8), %xmm4
    addsd   (%r13, %r15, 8), %xmm4
    movsd   %xmm4, (%r11, %r15, 8)

    incq    %r15
    jmp     .Lp2z_scalar

.Lp2z_done:

    # ---------------- Phase 3 ----------------
    # w[i] += alpha * sum_j(A[i*n+j]*x[j])
    movsd   8(%rsp), %xmm7           # alpha
    xorq    %r14, %r14

.Lp3_i:
    movq    (%rsp), %rbx
    cmpq    %rbx, %r14
    jge     .Lp3_done

    movq    %r14, %r15
    imulq   %rbx, %r15
    movq    24(%rsp), %rcx
    leaq    (%rcx, %r15, 8), %rdi

    vxorpd  %ymm2, %ymm2, %ymm2
    xorpd   %xmm0, %xmm0             # scalar tail accumulator

    xorq    %r15, %r15
    movq    %rbx, %r9
    andq    $-4, %r9

.Lp3_j_vec:
    cmpq    %r9, %r15
    jge     .Lp3_j_scalar

    vmovupd (%rdi, %r15, 8), %ymm4
    vmovupd (%r11, %r15, 8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    addq    $4, %r15
    jmp     .Lp3_j_vec

.Lp3_j_scalar:
    cmpq    %rbx, %r15
    jge     .Lp3_reduce

    movsd   (%rdi, %r15, 8), %xmm4
    mulsd   (%r11, %r15, 8), %xmm4
    addsd   %xmm4, %xmm0

    incq    %r15
    jmp     .Lp3_j_scalar

.Lp3_reduce:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    addsd   %xmm0, %xmm2
    mulsd   %xmm7, %xmm2             # * alpha
    addsd   (%r10, %r14, 8), %xmm2
    movsd   %xmm2, (%r10, %r14, 8)

    incq    %r14
    jmp     .Lp3_i

.Lp3_done:
    vzeroupper

    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    movq    %rbp, %rsp
    popq    %rbp
    ret

.size gemver, .-gemver
