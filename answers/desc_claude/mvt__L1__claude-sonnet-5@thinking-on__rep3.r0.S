    .text
    .globl mvt
    .type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# rdi = n
# rsi = x1
# rdx = x2
# rcx = y_1
# r8  = y_2
# r9  = A

mvt:
    pushq   %rbx

    # n4 = largest multiple of 4 <= n  (used as the vectorized bound)
    movq    %rdi, %rbx
    andq    $-4, %rbx

    #############################################
    # Loop 1: x1[i] += sum_j A[i*n+j] * y_1[j]
    #############################################
    xorq    %r10, %r10            # i = 0
.L1_outer:
    cmpq    %rdi, %r10
    jge     .L1_done

    movq    %r10, %r11
    imulq   %rdi, %r11            # r11 = i*n
    leaq    (%r9,%r11,8), %r11    # r11 = A + i*n*8  (row pointer)

    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator vector
    xorq    %rax, %rax            # j = 0

.L1_vec:
    cmpq    %rbx, %rax
    jge     .L1_tail
    vmovupd (%r11,%rax,8), %ymm1
    vmovupd (%rcx,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .L1_vec

.L1_tail:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0    # xmm0[0] = total vector sum

.L1_scalar:
    cmpq    %rdi, %rax
    jge     .L1_store
    vmovsd  (%r11,%rax,8), %xmm1
    vmovsd  (%rcx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .L1_scalar

.L1_store:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)
    incq    %r10
    jmp     .L1_outer
.L1_done:

    #############################################
    # Loop 2: x2[i] += sum_j A[j*n+i] * y_2[j]
    # (iterate j outer, i inner, vectorized over i)
    #############################################
    xorq    %r10, %r10            # j = 0
.L2_outer:
    cmpq    %rdi, %r10
    jge     .L2_done

    movq    %r10, %r11
    imulq   %rdi, %r11            # r11 = j*n
    leaq    (%r9,%r11,8), %r11    # r11 = A + j*n*8  (row pointer)

    vmovsd  (%r8,%r10,8), %xmm0   # y_2[j]
    vbroadcastsd %xmm0, %ymm0

    xorq    %rax, %rax            # i = 0

.L2_vec:
    cmpq    %rbx, %rax
    jge     .L2_tail
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    addq    $4, %rax
    jmp     .L2_vec

.L2_tail:
    cmpq    %rdi, %rax
    jge     .L2_inner_done
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    incq    %rax
    jmp     .L2_tail

.L2_inner_done:
    incq    %r10
    jmp     .L2_outer
.L2_done:

    vzeroupper
    popq    %rbx
    ret

    .size mvt, .-mvt
