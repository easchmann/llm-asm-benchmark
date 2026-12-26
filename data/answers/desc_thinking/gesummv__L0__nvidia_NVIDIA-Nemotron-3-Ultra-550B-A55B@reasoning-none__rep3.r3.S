.text
.balign 32
.globl gesummv
.type gesummv, @function

gesummv:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n
    # xmm0 = alpha (double)
    # xmm1 = beta (double)
    # rcx = A
    # r8  = B
    # r9  = tmp
    # stack: x (16(%rbp)), y (24(%rbp))

    movq    %rdi, %r15        # r15 = n
    movq    %rcx, %r12        # r12 = A
    movq    %r8,  %r13        # r13 = B
    movq    %r9,  %r14        # r14 = tmp
    movq    16(%rbp), %rbx    # rbx = x
    movq    24(%rbp), %r10    # r10 = y

    # Broadcast alpha and beta to XMM registers (low 64-bit)
    # Keep them in XMM for scalar operations at the end
    # Also broadcast to YMM for vector FMA
    vbroadcastsd %xmm0, %ymm10   # ymm10 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm11   # ymm11 = [beta, beta, beta, beta]

    xorq    %rax, %rax        # i = 0

.L_outer_loop:
    cmpq    %r15, %rax
    jge     .L_outer_end

    # Zero accumulators (YMM)
    vxorpd  %ymm0, %ymm0, %ymm0     # sumA (ymm0)
    vxorpd  %ymm1, %ymm1, %ymm1     # sumB (ymm1)

    xorq    %rdx, %rdx        # j = 0

    # Addresses for current row i: A + i*n*8, B + i*n*8
    imulq   %r15, %rax, %r11          # r11 = i * n
    leaq    (%r12,%r11,8), %r8        # r8 = &A[i*n]
    leaq    (%r13,%r11,8), %r9        # r9 = &B[i*n]

.L_inner_loop_vec:
    # Vectorized loop: process 4 elements per iteration (AVX2 ymm = 4 doubles)
    leaq    4(%rdx), %r11
    cmpq    %r15, %r11
    jg      .L_inner_loop_scalar

    # Load 4 x values
    vmovupd (%rbx,%rdx,8), %ymm2      # x[j..j+3]
    # Load 4 A values
    vmovupd (%r8,%rdx,8), %ymm3       # A[i*n + j ..]
    # Load 4 B values
    vmovupd (%r9,%rdx,8), %ymm4       # B[i*n + j ..]

    # sumA += A * x
    vfmadd231pd %ymm2, %ymm3, %ymm0
    # sumB += B * x
    vfmadd231pd %ymm2, %ymm4, %ymm1

    addq    $4, %rdx
    jmp     .L_inner_loop_vec

.L_inner_loop_scalar:
    cmpq    %r15, %rdx
    jge     .L_reduce

    # Scalar cleanup for remaining 1-3 elements
    vmovsd  (%rbx,%rdx,8), %xmm2      # x[j]
    vmovsd  (%r8,%rdx,8), %xmm3       # A[i*n+j]
    vmovsd  (%r9,%rdx,8), %xmm4       # B[i*n+j]

    # sumA_low += A * x
    vmulsd  %xmm2, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0       # sumA low
    # sumB_low += B * x
    vmulsd  %xmm2, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1       # sumB low

    incq    %rdx
    jmp     .L_inner_loop_scalar

.L_reduce:
    # Horizontal sum of ymm0 (sumA) and ymm1 (sumB)
    # ymm0 = [s0, s1, s2, s3]
    vextractf128 $1, %ymm0, %xmm3     # xmm3 = [s2, s3]
    vaddpd  %xmm3, %xmm0, %xmm0       # xmm0 = [s0+s2, s1+s3]
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0 = [s0+s1+s2+s3, ...]
    vmovsd  %xmm0, (%r14,%rax,8)      # tmp[i] = sumA

    vextractf128 $1, %ymm1, %xmm3     # xmm3 = [s2, s3]
    vaddpd  %xmm3, %xmm1, %xmm1       # xmm1 = [s0+s2, s1+s3]
    vhaddpd %xmm1, %xmm1, %xmm1       # xmm1 = [sumB, ...]

    # y[i] = alpha * tmp[i] + beta * sumB
    # alpha is in xmm10 (low of ymm10), beta in xmm11 (low of ymm11)
    vmulsd  %xmm0, %xmm10, %xmm0      # alpha * tmp[i]
    vmulsd  %xmm1, %xmm11, %xmm1      # beta * sumB
    vaddsd  %xmm1, %xmm0, %xmm0       # result
    vmovsd  %xmm0, (%r10,%rax,8)      # y[i] = result

    incq    %rax
    jmp     .L_outer_loop

.L_outer_end:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gesummv, .-gesummv
