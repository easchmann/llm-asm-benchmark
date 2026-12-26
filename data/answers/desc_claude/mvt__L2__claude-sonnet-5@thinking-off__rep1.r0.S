# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# x1 = x1 + A * y_1
# x2 = x2 + A^T * y_2
#
# Args (SysV):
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
    testq   %rdi, %rdi
    jle     .Ldone

    # ---- Part 1: x1 = x1 + A * y_1 ----
    # for i in [0, n): sum = dot(A[i,:], y_1); x1[i] += sum
    xorq    %r10, %r10          # i = 0
.Lrow_loop:
    # compute row pointer A + i*n*8
    movq    %r10, %rax
    imulq   %rdi, %rax
    leaq    (%r9,%rax,8), %r11  # r11 = &A[i*n]

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax          # j = 0
    movq    %rdi, %r8d_dummy_unused   # placeholder removed below
.Lrow_vec:
    movq    %rdi, %rbx
    subq    %rax, %rbx
    cmpq    $4, %rbx
    jl      .Lrow_tail_setup

    vmovupd (%r11,%rax,8), %ymm1
    vmovupd (%rcx,%rax,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %rax
    jmp     .Lrow_vec

.Lrow_tail_setup:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm0, %xmm0
    # scalar accumulator in low of xmm0 now; continue tail with scalar add
.Lrow_tail:
    cmpq    %rdi, %rax
    jge     .Lrow_done
    vmovsd  (%r11,%rax,8), %xmm1
    vmovsd  (%rcx,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lrow_tail

.Lrow_done:
    vmovsd  (%rsi,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)

    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow_loop

    # ---- Part 2: x2 = x2 + A^T * y_2 ----
    # for i in [0, n): for j in [0, n): x2[j] += A[i*n+j] * y_2[i]
    xorq    %r10, %r10          # i = 0
.Lcol_outer:
    movq    %r10, %rax
    imulq   %rdi, %rax
    leaq    (%r9,%rax,8), %r11  # r11 = &A[i*n]

    vmovsd  (%r8,%r10,8), %xmm3  # y_2[i] scalar
    vmovddup %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3   # broadcast y_2[i] into ymm3

    xorq    %rax, %rax          # j = 0
.Lcol_vec:
    movq    %rdi, %rbx
    subq    %rax, %rbx
    cmpq    $4, %rbx
    jl      .Lcol_tail

    vmovupd (%r11,%rax,8), %ymm1      # A[i, j..j+3]
    vmovupd (%rdx,%rax,8), %ymm2      # x2[j..j+3]
    vfmadd231pd %ymm3, %ymm1, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    addq    $4, %rax
    jmp     .Lcol_vec

.Lcol_tail:
    cmpq    %rdi, %rax
    jge     .Lcol_done
    vmovsd  (%r11,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)
    incq    %rax
    jmp     .Lcol_tail

.Lcol_done:
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lcol_outer

.Ldone:
    vzeroupper
    ret
    .size mvt, .-mvt
