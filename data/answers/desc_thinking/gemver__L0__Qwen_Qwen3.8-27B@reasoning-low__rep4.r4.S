.text
.globl gemver
.type gemver, @function

# System V AMD64 ABI:
#   %rdi = n, %xmm0 = alpha, %xmm1 = beta
#   %rsi = A, %rdx = u1, %rcx = v1
#   %r8 = u2, %r9 = v2
#   [rsp+8] = w, [rsp+16] = x, [rsp+24] = y, [rsp+32] = z

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    subq    $64, %rsp

    # Save arguments
    # rbp = entry_rsp - 8
    # [rbp+8]=ret, [rbp+16]=w, [rbp+24]=x, [rbp+32]=y, [rbp+40]=z
    movq    %rdi, %rbx              # n
    vmovsd  %xmm0, -48(%rbp)       # alpha
    vmovsd  %xmm1, -56(%rbp)       # beta
    movq    %rsi, %r12             # A
    movq    %rdx, %r13             # u1
    movq    %rcx, %r14             # v1
    movq    %r8,  %r15             # u2
    movq    %r9,  -64(%rbp)       # v2
    movq    16(%rbp), -72(%rbp)   # w
    movq    24(%rbp), -80(%rbp)   # x
    movq    32(%rbp), -88(%rbp)   # y
    movq    40(%rbp), -96(%rbp)   # z

    testq   %rbx, %rbx
    jle     .Lend

    ############################################################
    # LOOP 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    ############################################################
    movq    $0, %rax

.L1_outer:
    vmovsd  (%r13, %rax, 8), %xmm5
    vmovsd  (%r15, %rax, 8), %xmm6
    vbroadcastsd %xmm5, %ymm0
    vbroadcastsd %xmm6, %ymm1

    movq    %rbx, %rdx
    imulq   %rax, %rdx
    leaq    (%r12, %rdx, 8), %r8

    movq    %rbx, %rdx
    andq    $-4, %rdx
    salq    $3, %rdx
    movq    $0, %rcx

.L1_vec:
    cmpq    %rcx, %rdx
    jge     .L1_vec_end
    vmovupd (%r14, %rcx), %ymm2
    movq    -64(%rbp), %r11
    vmovupd (%r11, %rcx), %ymm3
    vmovupd (%r8, %rcx), %ymm4
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r8, %rcx)
    addq    $32, %rcx
    jmp     .L1_vec

.L1_vec_end:
    shrq    $3, %rcx

.L1_scalar:
    cmpq    %rcx, %rbx
    jge     .L1_next_i
    vmovsd  (%r14, %rcx, 8), %xmm7
    vmulsd  %xmm5, %xmm7, %xmm7
    movq    -64(%rbp), %r11
    vmovsd  (%r11, %rcx, 8), %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm8
    vaddsd  (%r8, %rcx, 8), %xmm8, %xmm8
    vmovsd  %xmm8, (%r8, %rcx, 8)
    incq    %rcx
    jmp     .L1_scalar

.L1_next_i:
    incq    %rax
    cmpq    %rax, %rbx
    jl      .L1_outer

    ############################################################
    # LOOP 2: x[i] += beta * A[j*n+i] * y[j]
    # Rewritten: for j: x[i] += (beta*y[j]) * A[j*n+i]
    ############################################################
    movq    $0, %rax

.L2_outer:
    movq    -88(%rbp), %rdx
    vmovsd  (%rdx, %rax, 8), %xmm5
    vmulsd  -56(%rbp), %xmm5, %xmm5
    vbroadcastsd %xmm5, %ymm0

    movq    %rbx, %rdx
    imulq   %rax, %rdx
    leaq    (%r12, %rdx, 8), %r8

    movq    -80(%rbp), %r9

    movq    %rbx, %rdx
    andq    $-4, %rdx
    salq    $3, %rdx
    movq    $0, %rcx

.L2_vec:
    cmpq    %rcx, %rdx
    jge     .L2_vec_end
    vmovupd (%r8, %rcx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r9, %rcx), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9, %rcx)
    addq    $32, %rcx
    jmp     .L2_vec

.L2_vec_end:
    shrq    $3, %rcx

.L2_scalar:
    cmpq    %rcx, %rbx
    jge     .L2_next_j
    vmovsd  (%r8, %rcx, 8), %xmm7
    vmulsd  %xmm5, %xmm7, %xmm7
    vmovsd  (%r9, %rcx, 8), %xmm8
    vaddsd  %xmm7, %xmm8, %xmm8
    vmovsd  %xmm8, (%r9, %rcx, 8)
    incq    %rcx
    jmp     .L2_scalar

.L2_next_j:
    incq    %rax
    cmpq    %rax, %rbx
    jl      .L2_outer

    ############################################################
    # LOOP 3: x[i] += z[i]
    ############################################################
    movq    -80(%rbp), %r9
    movq    -96(%rbp), %r10

    movq    %rbx, %rdx
    andq    $-4, %rdx
    salq    $3, %rdx
    movq    $0, %rcx

.L3_vec:
    cmpq    %rcx, %rdx
    jge     .L3_vec_end
    vmovupd (%r9, %rcx), %ymm0
    vmovupd (%r10, %rcx), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9, %rcx)
    addq    $32, %rcx
    jmp     .L3_vec

.L3_vec_end:
    shrq    $3, %rcx

.L3_scalar:
    cmpq    %rcx, %rbx
    jge     .L3_end
    vmovsd  (%r10, %rcx, 8), %xmm0
    vmovsd  (%r9, %rcx, 8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9, %rcx, 8)
    incq    %rcx
    jmp     .L3_scalar

.L3_end:

    ############################################################
    # LOOP 4: w[i] += alpha * sum_j(A[i*n+j] * x[j])
    ############################################################
    movq    -80(%rbp), %r9
    movq    -72(%rbp), %r10
    movq    $0, %rax

.L4_outer:
    movq    %rbx, %rdx
    imulq   %rax, %rdx
    leaq    (%r12, %rdx, 8), %r8

    vxorpd  %ymm0, %ymm0, %ymm0

    movq    %rbx, %rdx
    andq    $-4, %rdx
    salq    $3, %rdx
    movq    $0, %rcx

.L4_vec:
    cmpq    %rcx, %rdx
    jge     .L4_vec_end
    vmovupd (%r8, %rcx), %ymm1
    vmovupd (%r9, %rcx), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rcx
    jmp     .L4_vec

.L4_vec_end:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vshufpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    shrq    $3, %rcx

.L4_scalar:
    cmpq    %rcx, %rbx
    jge     .L4_finish
    vmovsd  (%r8, %rcx, 8), %xmm1
    vmulsd  (%r9, %rcx, 8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .L4_scalar

.L4_finish:
    vmulsd  -48(%rbp), %xmm0, %xmm0
    vmovsd  (%r10, %rax, 8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10, %rax, 8)

    incq    %rax
    cmpq    %rax, %rbx
    jl      .L4_outer

.Lend:
    addq    $64, %rsp
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.size gemver, .-gemver
