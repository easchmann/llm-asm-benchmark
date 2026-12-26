.section .text
.globl gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
gemver:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Preserve alpha and beta in xmm6, xmm7
    vmovsd  %xmm0, %xmm6          # alpha
    vmovsd  %xmm1, %xmm7          # beta

    # Save u2, v2 (passed in r8, r9) into callee-saved registers
    movq    %r8, %r14             # u2
    movq    %r9, %r15             # v2

    # Load stack arguments: w, x, y, z
    movq    56(%rsp), %r8         # w
    movq    64(%rsp), %r9         # x
    movq    72(%rsp), %r10        # y
    movq    80(%rsp), %r11        # z

    # Save remaining register arguments
    movq    %rdi, %rbx            # n
    movq    %rsi, %rbp            # A
    movq    %rdx, %r12            # u1
    movq    %rcx, %r13            # v1

    # Precompute n_vec = n & ~3 and n8 = n*8
    movq    %rbx, %rdx
    andq    $~3, %rdx             # n_vec
    movq    %rbx, %rax
    shlq    $3, %rax              # n8 = n*8

    ################################################################
    # Stage 1: A += u1*v1^T + u2*v2^T
    ################################################################
    movq    %rbp, %rcx            # row_ptr = A
    xorq    %rdi, %rdi            # i = 0
stage1_outer:
    cmpq    %rbx, %rdi
    jge     stage1_done

    vmovsd  (%r12, %rdi, 8), %xmm2        # u1[i]
    vmovsd  (%r14, %rdi, 8), %xmm3        # u2[i]
    vbroadcastsd %xmm2, %ymm0             # broadcast u1[i]
    vbroadcastsd %xmm3, %ymm1             # broadcast u2[i]

    xorq    %rsi, %rsi            # j = 0
stage1_vec_loop:
    cmpq    %rdx, %rsi
    jge     stage1_scalar_loop

    vmovupd (%r13, %rsi, 8), %ymm2        # v1[j:j+4]
    vmovupd (%r15, %rsi, 8), %ymm3        # v2[j:j+4]
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd (%rcx, %rsi, 8), %ymm4        # A[row_ptr + j]
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx, %rsi, 8)

    addq    $4, %rsi
    jmp     stage1_vec_loop

stage1_scalar_loop:
    cmpq    %rbx, %rsi
    jge     stage1_outer_next
    movsd   (%r13, %rsi, 8), %xmm2
    movsd   (%r15, %rsi, 8), %xmm3
    mulsd   %xmm0, %xmm2                  # xmm0 = u1[i]
    mulsd   %xmm1, %xmm3                  # xmm1 = u2[i]
    addsd   %xmm3, %xmm2
    movsd   (%rcx, %rsi, 8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%rcx, %rsi, 8)
    incq    %rsi
    jmp     stage1_scalar_loop

stage1_outer_next:
    addq    %rax, %rcx            # row_ptr += n*8
    incq    %rdi
    jmp     stage1_outer

stage1_done:

    ################################################################
    # Stage 2: x += beta * A^T * y
    ################################################################
    movq    %rbp, %rcx            # row_ptr = A (j=0)
    xorq    %rdi, %rdi            # j = 0
stage2_outer:
    cmpq    %rbx, %rdi
    jge     stage2_done

    vmovsd  (%r10, %rdi, 8), %xmm2        # y[j]
    mulsd   %xmm7, %xmm2                  # beta * y[j]  (beta in xmm7)
    vbroadcastsd %xmm2, %ymm0

    xorq    %rsi, %rsi            # i = 0
stage2_vec_loop:
    cmpq    %rdx, %rsi
    jge     stage2_scalar_loop

    vmovupd (%rcx, %rsi, 8), %ymm1        # A[j*n + i]
    vmovupd (%r9, %rsi, 8), %ymm2         # x[i]
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9, %rsi, 8)

    addq    $4, %rsi
    jmp     stage2_vec_loop

stage2_scalar_loop:
    cmpq    %rbx, %rsi
    jge     stage2_outer_next
    movsd   (%rcx, %rsi, 8), %xmm1
    mulsd   %xmm0, %xmm1                  # xmm0 = beta*y[j]
    movsd   (%r9, %rsi, 8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r9, %rsi, 8)
    incq    %rsi
    jmp     stage2_scalar_loop

stage2_outer_next:
    addq    %rax, %rcx            # row_ptr += n*8
    incq    %rdi
    jmp     stage2_outer

stage2_done:

    ################################################################
    # Stage 3: x += z
    ################################################################
    xorq    %rdi, %rdi            # i = 0
stage3_vec_loop:
    cmpq    %rdx, %rdi
    jge     stage3_scalar_loop

    vmovupd (%r9, %rdi, 8), %ymm0         # x[i:i+4]
    vmovupd (%r11, %rdi, 8), %ymm1        # z[i:i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9, %rdi, 8)

    addq    $4, %rdi
    jmp     stage3_vec_loop

stage3_scalar_loop:
    cmpq    %rbx, %rdi
    jge     stage3_done
    movsd   (%r9, %rdi, 8), %xmm0
    addsd   (%r11, %rdi, 8), %xmm0
    movsd   %xmm0, (%r9, %rdi, 8)
    incq    %rdi
    jmp     stage3_scalar_loop

stage3_done:

    ################################################################
    # Stage 4: w += alpha * A * x
    ################################################################
    movq    %rbp, %rcx            # row_ptr = A
    xorq    %rdi, %rdi            # i = 0
stage4_outer:
    cmpq    %rbx, %rdi
    jge     stage4_done

    vxorpd  %ymm2, %ymm2, %ymm2   # vector accumulator
    vxorpd  %xmm3, %xmm3, %xmm3   # scalar accumulator
    xorq    %rsi, %rsi            # j = 0
stage4_vec_loop:
    cmpq    %rdx, %rsi
    jge     stage4_vec_done

    vmovupd (%rcx, %rsi, 8), %ymm0        # A[i*n + j]
    vmovupd (%r9, %rsi, 8), %ymm1         # x[j]
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $4, %rsi
    jmp     stage4_vec_loop

stage4_vec_done:
    # Horizontal sum of ymm2 into xmm3
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm3, %xmm3

stage4_scalar_loop:
    cmpq    %rbx, %rsi
    jge     stage4_update_w
    movsd   (%rcx, %rsi, 8), %xmm0
    mulsd   (%r9, %rsi, 8), %xmm0
    addsd   %xmm0, %xmm3
    incq    %rsi
    jmp     stage4_scalar_loop

stage4_update_w:
    mulsd   %xmm6, %xmm3                  # alpha * sum  (alpha in xmm6)
    movsd   (%r8, %rdi, 8), %xmm0         # w[i]
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%r8, %rdi, 8)

    addq    %rax, %rcx            # row_ptr += n*8
    incq    %rdi
    jmp     stage4_outer

stage4_done:

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemver, .-gemver
