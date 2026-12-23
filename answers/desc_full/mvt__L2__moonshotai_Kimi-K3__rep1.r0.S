/* void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * x1 += A * y_1 ;  x2 += A^T * y_2   (A row-major n x n)
 *
 * System V AMD64:  rdi = n, rsi = x1, rdx = x2,
 *                  rcx = y_1, r8 = y_2, r9 = A
 */
    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              # r12 = n
    movq    %r9,  %r14              # r14 = &A[i][0] (row pointer)
    movq    %r12, %rbx
    andq    $-4, %rbx               # rbx = n & ~3  (end of 4-wide part)
    movq    %r12, %r11
    andq    $-8, %r11               # r11 = n & ~7  (end of 8-wide part)
    xorq    %r13, %r13              # i = 0

.Louter:
    cmpq    %r12, %r13
    jge     .Ldone

    vbroadcastsd (%r8,%r13,8), %ymm5    # ymm5 = y_2[i] in all lanes
    vxorpd  %ymm4, %ymm4, %ymm4         # dot-product accumulators for x1[i]
    vxorpd  %ymm6, %ymm6, %ymm6
    xorq    %r15, %r15                  # j = 0

.Lloop8:                                # 8 columns per iteration
    cmpq    %r11, %r15
    jge     .Lblock4
    vmovupd (%r14,%r15,8), %ymm0        # A[i][j   .. j+3]
    vmovupd 32(%r14,%r15,8), %ymm1      # A[i][j+4 .. j+7]

    vmovupd (%rcx,%r15,8), %ymm2        # x1 partial dot
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd 32(%rcx,%r15,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm6, %ymm6

    vmovupd (%rdx,%r15,8), %ymm2        # x2[j] += A[i][j] * y_2[i]
    vmulpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%r15,8)
    vmovupd 32(%rdx,%r15,8), %ymm3
    vmulpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, 32(%rdx,%r15,8)

    addq    $8, %r15
    jmp     .Lloop8

.Lblock4:                               # one 4-wide block if needed
    cmpq    %rbx, %r15
    jge     .Lreduce
    vmovupd (%r14,%r15,8), %ymm0
    vmovupd (%rcx,%r15,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd (%rdx,%r15,8), %ymm3
    vmulpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx,%r15,8)
    addq    $4, %r15

.Lreduce:                               # horizontal sum of ymm4+ymm6 -> xmm4[0]
    vaddpd  %ymm6, %ymm4, %ymm4
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4

.Ltail:                                 # scalar remainder columns
    cmpq    %r12, %r15
    jge     .Lrowdone
    vmovsd  (%r14,%r15,8), %xmm0
    vmovsd  (%rcx,%r15,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    vmovsd  (%rdx,%r15,8), %xmm2
    vmulsd  %xmm5, %xmm0, %xmm0         # xmm5 low lane = y_2[i]
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r15,8)
    incq    %r15
    jmp     .Ltail

.Lrowdone:                              # x1[i] += dot(A[i][:], y_1)
    vmovsd  (%rsi,%r13,8), %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r13,8)

    leaq    (%r14,%r12,8), %r14         # advance to next row of A
    incq    %r13
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
