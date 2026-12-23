    .text
    .globl  mvt
    .type   mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# System V AMD64 argument registers:
#   rdi = n
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = A

mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    movq    %rdi, %r12
    andq    $-4, %r12              # r12 = n & ~3  (limit for 4-wide vectors)
    movq    %rdi, %r13
    andq    $-8, %r13              # r13 = n & ~7  (limit for 8-wide unrolling)

# ----------------------------------------------------------------------
# x1[i] += sum_j A[i*n+j] * y_1[j]
# (each row of A is contiguous, vectorize the dot product over j)
# ----------------------------------------------------------------------
    xorq    %r10, %r10             # r10 = i
.L1_outer:
    cmpq    %rdi, %r10
    jge     .L1_done

    movq    %r10, %rax
    imulq   %rdi, %rax
    leaq    (%r9,%rax,8), %r11     # r11 = &A[i*n]

    vxorpd  %ymm0, %ymm0, %ymm0    # accumulator 0
    vxorpd  %ymm2, %ymm2, %ymm2    # accumulator 1
    xorq    %rbx, %rbx             # rbx = j

.L1_vec8:
    cmpq    %r13, %rbx
    jge     .L1_vec4
    vmovupd (%r11,%rbx,8), %ymm1
    vmulpd  (%rcx,%rbx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 32(%r11,%rbx,8), %ymm1
    vmulpd  32(%rcx,%rbx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    addq    $8, %rbx
    jmp     .L1_vec8

.L1_vec4:
    cmpq    %r12, %rbx
    jge     .L1_reduce
    vmovupd (%r11,%rbx,8), %ymm1
    vmulpd  (%rcx,%rbx,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rbx

.L1_reduce:                        # horizontal sum of ymm0 + ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0    # xmm0[0] = partial row sum

.L1_scalar:                        # scalar tail
    cmpq    %rdi, %rbx
    jge     .L1_store
    vmovsd  (%r11,%rbx,8), %xmm1
    vmulsd  (%rcx,%rbx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rbx
    jmp     .L1_scalar

.L1_store:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)
    incq    %r10
    jmp     .L1_outer
.L1_done:

# ----------------------------------------------------------------------
# x2[i] += sum_j A[j*n+i] * y_2[j]
# (loops interchanged: walk A row by row and vectorize over i; every
#  x2[i] still accumulates its contributions in increasing j order)
# ----------------------------------------------------------------------
    xorq    %r10, %r10             # r10 = j
.L2_outer:
    cmpq    %rdi, %r10
    jge     .L2_done

    vbroadcastsd (%r8,%r10,8), %ymm3   # ymm3 = y_2[j] in all 4 lanes
    movq    %r10, %rax
    imulq   %rdi, %rax
    leaq    (%r9,%rax,8), %r11     # r11 = &A[j*n]
    xorq    %rbx, %rbx             # rbx = i

.L2_vec:
    cmpq    %r12, %rbx
    jge     .L2_scalar
    vmovupd (%r11,%rbx,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  (%rdx,%rbx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%rbx,8)
    addq    $4, %rbx
    jmp     .L2_vec

.L2_scalar:                        # scalar tail
    cmpq    %rdi, %rbx
    jge     .L2_next
    vmovsd  (%r11,%rbx,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1    # xmm3[0] holds y_2[j]
    vaddsd  (%rdx,%rbx,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rbx,8)
    incq    %rbx
    jmp     .L2_scalar

.L2_next:
    incq    %r10
    jmp     .L2_outer
.L2_done:

    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
