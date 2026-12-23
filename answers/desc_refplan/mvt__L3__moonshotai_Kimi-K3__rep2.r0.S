# mvt: x1 += A * y_1 ; x2 += A^T * y_2
#
# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# System V:  rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Register use:
#   r9  = pointer to current row of A (advances by 8*n per row)
#   r10 = i (row index),  r11 = j (column index)
#   rax = n & -4 (vector loop bound)
#   ymm2 = dot-product accumulator (A row . y_1)
#   ymm3 = y_2[i] broadcast to all four lanes
#   ymm4, ymm5 = temporaries
# Only caller-saved registers are used; the stack is not touched.

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n & -4 (multiple-of-4 column bound)
    xorl    %r10d, %r10d            # i = 0

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    vxorpd  %ymm2, %ymm2, %ymm2     # sum = 0
    vbroadcastsd (%r8,%r10,8), %ymm3 # ymm3 = y_2[i] in all lanes

    xorl    %r11d, %r11d            # j = 0

    # Vector part: process columns j..j+3 while j < n & -4
.Lvec_loop:
    cmpq    %rax, %r11
    jge     .Lvec_done
    vmovupd (%r9,%r11,8), %ymm4     # ymm4 = A[i][j..j+3]
    vmulpd  (%rcx,%r11,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2     # sum += A[i][j..j+3] * y_1[j..j+3]
    vmulpd  %ymm3, %ymm4, %ymm4     # ymm4 = A[i][j..j+3] * y_2[i]
    vaddpd  (%rdx,%r11,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r11,8)    # x2[j..j+3] += A[i][j..j+3] * y_2[i]
    addq    $4, %r11
    jmp     .Lvec_loop
.Lvec_done:

    # Horizontal reduction of ymm2 into xmm2 (low lane)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2     # fold high 128 into low 128
    vunpckhpd %xmm2, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2     # xmm2 = lane0 + lane1 + lane2 + lane3

    # Scalar part: remaining columns while j < n
.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lscalar_done
    vmovsd  (%r9,%r11,8), %xmm4     # xmm4 = A[i][j]
    vmulsd  (%rcx,%r11,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2     # sum += A[i][j] * y_1[j]
    vmulsd  %xmm3, %xmm4, %xmm4     # xmm4 = A[i][j] * y_2[i]
    vaddsd  (%rdx,%r11,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r11,8)    # x2[j] += A[i][j] * y_2[i]
    incq    %r11
    jmp     .Lscalar_loop
.Lscalar_done:

    vaddsd  (%rsi,%r10,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%r10,8)    # x1[i] += sum

    leaq    (%r9,%rdi,8), %r9       # advance A row pointer by 8*n bytes
    incq    %r10                    # i++
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
