# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# rdi = n
# rsi = x1
# rdx = x2
# rcx = y_1
# r8  = y_2
# r9  = A
#
# x1[i] += sum_j A[i*n+j] * y_1[j]      (row i dot y_1)
# x2[j] += sum_i A[i*n+j] * y_2[i]      (column j dot y_2, accumulated per row)

.text
.globl mvt
.type mvt,@function
mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    # Save needed regs
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r10      # n
    movq    %rsi, %r11      # x1
    movq    %rdx, %r12      # x2
    movq    %rcx, %r13      # y_1
    movq    %r8,  %r14      # y_2
    movq    %r9,  %r15      # A

    xorq    %rbx, %rbx      # i = 0

.Lrow_loop:
    # row pointer: A + i*n*8
    movq    %rbx, %rax
    imulq   %r10, %rax
    leaq    (%r15,%rax,8), %rdi    # rdi = row pointer A[i*n]

    xorq    %rcx, %rcx             # j = 0

    vxorpd  %ymm0, %ymm0, %ymm0    # sum for x1[i] (4 doubles)
    vxorpd  %ymm1, %ymm1, %ymm1    # second accumulator for x1[i]

    movq    %r10, %r8
    movq    %r8, %r9
    andq    $-4, %r9               # n rounded down to multiple of 4

    # broadcast y_2[i]
    vmovsd  (%r14,%rbx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2      # y2i broadcast

.Lcol_loop_vec:
    cmpq    %r9, %rcx
    jge     .Lcol_loop_tail

    # load A row chunk
    vmovupd (%rdi,%rcx,8), %ymm3
    # load y_1 chunk
    vmovupd (%r13,%rcx,8), %ymm4
    vfmadd231pd %ymm3, %ymm4, %ymm0   # sum0 += A*y1

    # x2[j..j+3] += A_chunk * y2i
    vmovupd (%r12,%rcx,8), %ymm5
    vfmadd231pd %ymm3, %ymm2, %ymm5
    vmovupd %ymm5, (%r12,%rcx,8)

    addq    $4, %rcx
    jmp     .Lcol_loop_vec

.Lcol_loop_tail:
    # horizontal sum of ymm0 into scalar
    vextractf128 $1, %ymm0, %xmm6
    vaddpd  %xmm6, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm0, %xmm7     # xmm7 = partial sum scalar

.Lcol_loop_scalar:
    cmpq    %r8, %rcx
    jge     .Lrow_done

    vmovsd  (%rdi,%rcx,8), %xmm3
    vmovsd  (%r13,%rcx,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm7, %xmm7

    vmovsd  (%r12,%rcx,8), %xmm5
    vmulsd  %xmm2, %xmm3, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r12,%rcx,8)

    incq    %rcx
    jmp     .Lcol_loop_scalar

.Lrow_done:
    vmovsd  (%r11,%rbx,8), %xmm0
    vaddsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rbx,8)

    incq    %rbx
    cmpq    %r10, %rbx
    jl      .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    ret
.size mvt, .-mvt
