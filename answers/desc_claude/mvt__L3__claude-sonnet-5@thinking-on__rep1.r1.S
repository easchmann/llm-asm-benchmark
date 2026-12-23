# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# x1[i] += sum_j A[i*n+j] * y_1[j]
# x2[j] += sum_i A[i*n+j] * y_2[i]   (computed by walking rows of A once)
#
# Arguments (SysV AMD64):
#   rdi = n
#   rsi = x1
#   rdx = x2
#   rcx = y_1
#   r8  = y_2
#   r9  = A

    .text
    .globl mvt
    .type mvt,@function
mvt:
    pushq   %r14
    pushq   %r12

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %rax          # rax = n
    andq    $-4, %rax           # rax = n rounded down to multiple of 4 (vector count)
    leaq    (,%rdi,8), %r14     # r14 = stride in bytes = n*8
    movq    %r9, %r11           # r11 = rowPtr = A (start of row 0)
    xorq    %r10, %r10          # r10 = i = 0

.Louter:
    cmpq    %rdi, %r10
    jge     .Ldone

    # ---- dot1 = dot(rowPtr[0..n-1], y_1[0..n-1]) ----
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r12, %r12

.Ldot_vec:
    cmpq    %rax, %r12
    jge     .Ldot_horiz
    vmovupd (%r11,%r12,8), %ymm1
    vmovupd (%rcx,%r12,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r12
    jmp     .Ldot_vec

.Ldot_horiz:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0      # xmm0 = [lane0+lane2, lane1+lane3]
    vhaddpd %xmm0, %xmm0, %xmm0      # xmm0[0] = total vector sum

.Ldot_rem:
    cmpq    %rdi, %r12
    jge     .Ldot_done
    vmovsd  (%r11,%r12,8), %xmm1
    vmovsd  (%rcx,%r12,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r12
    jmp     .Ldot_rem

.Ldot_done:
    vmovsd  (%rsi,%r10,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%r10,8)

    # ---- x2[j] += rowPtr[j] * y_2[i]  for all j ----
    vmovsd  (%r8,%r10,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    xorq    %r12, %r12

.Laxpy_vec:
    cmpq    %rax, %r12
    jge     .Laxpy_rem
    vmovupd (%r11,%r12,8), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vmovupd (%rdx,%r12,8), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r12,8)
    addq    $4, %r12
    jmp     .Laxpy_vec

.Laxpy_rem:
    cmpq    %rdi, %r12
    jge     .Laxpy_done
    vmovsd  (%r11,%r12,8), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vmovsd  (%rdx,%r12,8), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%r12,8)
    incq    %r12
    jmp     .Laxpy_rem

.Laxpy_done:
    addq    %r14, %r11          # advance to next row
    incq    %r10
    jmp     .Louter

.Ldone:
    vzeroupper
    popq    %r12
    popq    %r14
    retq

    .size mvt, .-mvt
