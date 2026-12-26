# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# x1 = x1 + A  * y_1
# x2 = x2 + A^T * y_2
#
# Arguments (System V AMD64):
#   rdi = n
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = A

    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq   %r12
    pushq   %r13

    # r13 = A base (kept for the whole function)
    movq    %r9, %r13

    # r12 = n rounded down to a multiple of 4 (vector loop bound)
    movq    %rdi, %r12
    andq    $-4, %r12

    # ---------------------------------------------------------
    # Loop 1: x1[i] += sum_j A[i*n+j] * y_1[j]
    # ---------------------------------------------------------
    movq    %r13, %r10          # r10 = row pointer = A
    xorq    %rax, %rax          # rax = i = 0

.L1_outer:
    cmpq    %rdi, %rax
    jge     .L1_done

    xorq    %r11, %r11          # r11 = j = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator

.L1_vec:
    cmpq    %r12, %r11
    jge     .L1_vec_done
    vmovupd (%r10,%r11,8), %ymm1
    vmovupd (%rcx,%r11,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r11
    jmp     .L1_vec
.L1_vec_done:

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0  # xmm0[0] = sum of the 4 vector lanes

.L1_scalar:
    cmpq    %rdi, %r11
    jge     .L1_scalar_done
    vmovsd  (%r10,%r11,8), %xmm1
    vmovsd  (%rcx,%r11,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    jmp     .L1_scalar
.L1_scalar_done:

    vmovsd  (%rsi,%rax,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)

    leaq    (%r10,%rdi,8), %r10  # advance row pointer by n doubles
    incq    %rax
    jmp     .L1_outer
.L1_done:

    # ---------------------------------------------------------
    # Loop 2: x2[j] += sum_i A[i*n+j] * y_2[i]   (A^T * y_2)
    # ---------------------------------------------------------
    movq    %r13, %r10          # reset row pointer = A
    xorq    %rax, %rax          # rax = i = 0

.L2_outer:
    cmpq    %rdi, %rax
    jge     .L2_done

    vbroadcastsd (%r8,%rax,8), %ymm3   # broadcast y_2[i]

    xorq    %r11, %r11          # r11 = j = 0

.L2_vec:
    cmpq    %r12, %r11
    jge     .L2_vec_done
    vmovupd (%r10,%r11,8), %ymm1       # A[i*n + j .. j+3]
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd (%rdx,%r11,8), %ymm2       # x2[j .. j+3]
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%r11,8)
    addq    $4, %r11
    jmp     .L2_vec
.L2_vec_done:

.L2_scalar:
    cmpq    %rdi, %r11
    jge     .L2_scalar_done
    vmovsd  (%r10,%r11,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%rdx,%r11,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r11,8)
    incq    %r11
    jmp     .L2_scalar
.L2_scalar_done:

    leaq    (%r10,%rdi,8), %r10  # advance row pointer by n doubles
    incq    %rax
    jmp     .L2_outer
.L2_done:

    popq    %r13
    popq    %r12
    ret

    .size mvt, .-mvt
