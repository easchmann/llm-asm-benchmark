# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# Args (SysV):
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y
#
# Computes: y[i] = alpha * sum_j A[i*n+j]*x[j] + beta * sum_j B[i*n+j]*x[j]

.text
.globl gesummv
.type gesummv,@function

gesummv:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    movq    %rdi, %r10        # r10 = n (save)
    xorq    %rax, %rax        # rax = i = 0

.Louter:
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    movq    %rax, %r11        # r11 = i
    imulq   %r10, %r11        # r11 = i*n
    leaq    (%rsi,%r11,8), %r12   # r12 = A + i*n*8  (row pointer A)
    leaq    (%rdx,%r11,8), %r13   # r13 = B + i*n*8  (row pointer B)

    xorq    %rbx, %rbx        # rbx = j = 0

    movq    %r10, %r14        # r14 = n (loop bound)
    cmpq    $4, %r14
    jl      .Linner_scalar_setup

    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    movq    %r10, %r15
    andq    $-4, %r15          # r15 = n rounded down to multiple of 4

.Lvec_loop:
    cmpq    %r15, %rbx
    jge     .Lvec_done
    vmovupd (%r8,%rbx,8), %ymm6        # x[j..j+3]
    vmovupd (%r12,%rbx,8), %ymm7       # A row
    vmovupd (%r13,%rbx,8), %ymm8       # B row
    vmulpd  %ymm6, %ymm7, %ymm7
    vmulpd  %ymm6, %ymm8, %ymm8
    vaddpd  %ymm7, %ymm4, %ymm4
    vaddpd  %ymm8, %ymm5, %ymm5
    addq    $4, %rbx
    jmp     .Lvec_loop

.Lvec_done:
    # horizontal sum ymm4 -> xmm2, ymm5 -> xmm3
    vextractf128 $1, %ymm4, %xmm9
    vaddpd  %xmm9, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmovapd %xmm4, %xmm2

    vextractf128 $1, %ymm5, %xmm10
    vaddpd  %xmm10, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vmovapd %xmm5, %xmm3

    vzeroupper

.Linner_scalar_setup:
.Linner_scalar:
    cmpq    %r10, %rbx
    jge     .Linner_done
    movsd   (%r8,%rbx,8), %xmm6       # x[j]
    movsd   (%r12,%rbx,8), %xmm7      # A[i][j]
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm2
    movsd   (%r13,%rbx,8), %xmm8      # B[i][j]
    mulsd   %xmm6, %xmm8
    addsd   %xmm8, %xmm3
    incq    %rbx
    jmp     .Linner_scalar

.Linner_done:
    # y[i] = alpha*xmm2 + beta*xmm3
    movsd   %xmm2, %xmm11
    mulsd   %xmm0, %xmm11      # alpha * sumA
    movsd   %xmm3, %xmm12
    mulsd   %xmm1, %xmm12      # beta * sumB
    addsd   %xmm12, %xmm11
    movsd   %xmm11, (%r9,%rax,8)

    incq    %rax
    cmpq    %r10, %rax
    jl      .Louter

    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12

.Ldone:
    ret

.size gesummv, .-gesummv
