    .text
    .globl  mvt
    .type   mvt, @function
# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Single pass over the rows of A: for row i,
#   x1[i] += sum_j A[i][j] * y_1[j]        (dot product)
#   x2[j] += A[i][j] * y_2[i]              for all j
mvt:
    pushq   %r12
    movq    %rdi, %r12
    andq    $-4, %r12                  # r12 = n rounded down to a multiple of 4
    xorq    %r10, %r10                 # i = 0
    movq    %r9, %r11                  # r11 = &A[i][0]

.Lrow:
    vbroadcastsd (%r8,%r10,8), %ymm3   # ymm3 = y_2[i] in all four lanes
    vxorpd  %ymm0, %ymm0, %ymm0        # vector accumulator for the dot product
    xorq    %rax, %rax                 # j = 0
    cmpq    %r12, %rax                 # skip vector loop if n < 4
    jae     .Lrem_setup

.Lvec:                                 # process 4 columns per iteration
    vmovupd (%r11,%rax,8), %ymm1       # A[i][j..j+3]
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0        # acc += A[i][j..] * y_1[j..]
    vmulpd  %ymm1, %ymm3, %ymm4
    vaddpd  (%rdx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%rax,8)       # x2[j..] += A[i][j..] * y_2[i]
    addq    $4, %rax
    cmpq    %r12, %rax
    jb      .Lvec

.Lrem_setup:
    vxorpd  %xmm5, %xmm5, %xmm5        # scalar accumulator for the remainder
.Lrem:                                 # remaining columns j = r12..n-1
    cmpq    %rdi, %rax
    jae     .Lreduce
    vmovsd  (%r11,%rax,8), %xmm1       # A[i][j]
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm5, %xmm5        # acc += A[i][j] * y_1[j]
    vmulsd  %xmm1, %xmm3, %xmm4
    vaddsd  (%rdx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%rax,8)       # x2[j] += A[i][j] * y_2[i]
    incq    %rax
    jmp     .Lrem

.Lreduce:                              # horizontal sum of ymm0 plus scalar tail
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)       # x1[i] += dot product

    leaq    (%r11,%rdi,8), %r11        # advance to next row: r11 += n * 8 bytes
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow

    vzeroupper
    popq    %r12
    ret
    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
