    .globl gemver
    .type gemver, @function
    .text
    .align 16

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $160, %rsp

    # Save parameters (System V: doubles in XMM regs, pointers in integer regs)
    # rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    # stack: w, x, y, z (at 16, 24, 32, 40 from rbp)
    movq    %rdi, -8(%rbp)           # n
    movsd   %xmm0, -16(%rbp)         # alpha
    movsd   %xmm1, -24(%rbp)         # beta
    movq    %rsi, -32(%rbp)          # A
    movq    %rdx, -40(%rbp)          # u1
    movq    %rcx, -48(%rbp)          # v1
    movq    %r8,  -56(%rbp)          # u2
    movq    %r9,  -64(%rbp)          # v2
    movq    16(%rbp), %rax
    movq    %rax, -72(%rbp)          # w
    movq    24(%rbp), %rax
    movq    %rax, -80(%rbp)          # x
    movq    32(%rbp), %rax
    movq    %rax, -88(%rbp)          # y
    movq    40(%rbp), %rax
    movq    %rax, -96(%rbp)          # z

    # Save callee-saved registers
    movq    %rbx, -104(%rbp)
    movq    %r12, -112(%rbp)
    movq    %r13, -120(%rbp)
    movq    %r14, -128(%rbp)
    movq    %r15, -136(%rbp)

    # Load frequently used values
    movq    -8(%rbp), %r12           # r12 = n
    movq    -32(%rbp), %r13          # r13 = A

    # ============================================================
    # Step 1: A = A + u1*v1^T + u2*v2^T
    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    movq    -40(%rbp), %r14          # r14 = u1
    movq    -48(%rbp), %r15          # r15 = v1
    movq    -56(%rbp), %rbx          # rbx = u2
    movq    -64(%rbp), %rcx          # rcx = v2

    xorl    %edi, %edi               # i = 0
.Lstep1_outer:
    cmpq    %r12, %rdi
    jge     .Lstep1_done

    # Broadcast u1[i] and u2[i]
    movsd   (%r14, %rdi, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    movsd   (%rbx, %rdi, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Row pointer: &A[i*n]
    movq    %rdi, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax, 8), %rdx

    # Inner loop over columns j
    xorl    %esi, %esi               # j = 0
.Lstep1_inner:
    movq    $4, %rax
    addq    %rsi, %rax
    cmpq    %r12, %rax
    jge     .Lstep1_scalar

    # AVX2: process 4 elements
    vmovupd (%r15, %rsi, 8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm3
    vmovupd (%rcx, %rsi, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%rdx, %rsi, 8), %ymm3, %ymm3
    vmovupd %ymm3, (%rdx, %rsi, 8)

    addq    $4, %rsi
    jmp     .Lstep1_inner

.Lstep1_scalar:
    cmpq    %r12, %rsi
    jge     .Lstep1_next_row

    movsd   (%r15, %rsi, 8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   (%rcx, %rsi, 8), %xmm3
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   (%rdx, %rsi, 8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%rdx, %rsi, 8)

    incq    %rsi
    jmp     .Lstep1_scalar

.Lstep1_next_row:
    incq    %rdi
    jmp     .Lstep1_outer
.Lstep1_done:

    # ============================================================
    # Step 2: x = x + beta * A^T * y + z
    # x[i] += beta * sum_j A[j*n + i] * y[j] + z[i]
    # ============================================================
    movq    -88(%rbp), %r14          # r14 = y
    movq    -80(%rbp), %r15          # r15 = x
    movq    -96(%rbp), %rbx          # rbx = z

    xorl    %edi, %edi               # i = 0
.Lstep2_outer:
    cmpq    %r12, %rdi
    jge     .Lstep2_done

    # Check if 4 consecutive i values fit
    movq    $4, %rax
    addq    %rdi, %rax
    cmpq    %r12, %rax
    jge     .Lstep2_scalar_outer

    # AVX2: process 4 i values at a time
    # For a fixed j, A[j*n+i .. j*n+i+3] are contiguous (same row, consecutive cols)
    vpxor   %ymm0, %ymm0, %ymm0     # zero accumulator

    xorl    %esi, %esi               # j = 0
.Lstep2_inner:
    cmpq    %r12, %rsi
    jge     .Lstep2_inner_done

    # Element base index = j*n + i
    movq    %rsi, %rax
    imulq   %r12, %rax
    addq    %rdi, %rax

    movsd   (%r14, %rsi, 8), %xmm1   # y[j]
    vbroadcastsd %xmm1, %ymm1
    vmovupd (%r13, %rax, 8), %ymm2   # A[j*n+i .. j*n+i+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %rsi
    jmp     .Lstep2_inner
.Lstep2_inner_done:

    # x[i..i+3] = x[i..i+3] + beta * acc + z[i..i+3]
    movsd   -24(%rbp), %xmm3         # beta
    vbroadcastsd %xmm3, %ymm3
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  (%r15, %rdi, 8), %ymm0, %ymm0
    vaddpd  (%rbx, %rdi, 8), %ymm0, %ymm0
    vmovupd %ymm0, (%r15, %rdi, 8)

    addq    $4, %rdi
    jmp     .Lstep2_outer

.Lstep2_scalar_outer:
.Lstep2_scalar_loop:
    cmpq    %r12, %rdi
    jge     .Lstep2_done

    # Scalar: compute t = sum_j A[j*n+i] * y[j]
    xorpd   %xmm0, %xmm0
    xorl    %esi, %esi
.Lstep2_scalar_inner:
    cmpq    %r12, %rsi
    jge     .Lstep2_scalar_inner_done

    movq    %rsi, %rax
    imulq   %r12, %rax
    addq    %rdi, %rax

    movsd   (%r13, %rax, 8), %xmm1
    mulsd   (%r14, %rsi, 8), %xmm1
    addsd   %xmm1, %xmm0

    incq    %rsi
    jmp     .Lstep2_scalar_inner
.Lstep2_scalar_inner_done:

    # x[i] = x[i] + beta * t + z[i]
    mulsd   -24(%rbp), %xmm0
    movsd   (%r15, %rdi, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   (%rbx, %rdi, 8), %xmm0
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r15, %rdi, 8)

    incq    %rdi
    jmp     .Lstep2_scalar_loop
.Lstep2_done:

    # ============================================================
    # Step 3: w = w + alpha * A * x
    # w[i] += alpha * sum_j A[i*n + j] * x[j]
    # ============================================================
    movq    -72(%rbp), %rbx          # rbx = w
    # r15 = x, r13 = A, r12 = n (still valid)

    xorl    %edi, %edi               # i = 0
.Lstep3_outer:
    cmpq    %r12, %rdi
    jge     .Lstep3_done

    # Row pointer: &A[i*n]
    movq    %rdi, %rax
    imulq   %r12, %rax
    leaq    (%r13, %rax, 8), %rdx

    vpxor   %ymm0, %ymm0, %ymm0     # zero accumulator
    xorl    %esi, %esi               # j = 0
.Lstep3_inner:
    movq    $4, %rax
    addq    %rsi, %rax
    cmpq    %r12, %rax
    jge     .Lstep3_scalar

    vmovupd (%rdx, %rsi, 8), %ymm1   # A[i][j..j+3]
    vmovupd (%r15, %rsi, 8), %ymm2   # x[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rsi
    jmp     .Lstep3_inner

.Lstep3_scalar:
    cmpq    %r12, %rsi
    jge     .Lstep3_accum_done

    movsd   (%rdx, %rsi, 8), %xmm1
    mulsd   (%r15, %rsi, 8), %xmm1
    addsd   %xmm1, %xmm0

    incq    %rsi
    jmp     .Lstep3_scalar

.Lstep3_accum_done:
    # Reduce YMM accumulator to scalar
    vextractf128 $1, %ymm0, %xmm1
    addpd     %xmm1, %xmm0
    movhlps   %xmm0, %xmm1
    addsd     %xmm1, %xmm0

    # w[i] += alpha * dot
    mulsd     -16(%rbp), %xmm0
    movsd     (%rbx, %rdi, 8), %xmm1
    addsd     %xmm0, %xmm1
    movsd     %xmm1, (%rbx, %rdi, 8)

    incq    %rdi
    jmp     .Lstep3_outer
.Lstep3_done:

    # ============================================================
    # Epilogue
    # ============================================================
    vzeroupper

    movq    -104(%rbp), %rbx
    movq    -112(%rbp), %r12
    movq    -120(%rbp), %r13
    movq    -128(%rbp), %r14
    movq    -136(%rbp), %r15

    leave
    ret

    .size gemver, .-gemver
