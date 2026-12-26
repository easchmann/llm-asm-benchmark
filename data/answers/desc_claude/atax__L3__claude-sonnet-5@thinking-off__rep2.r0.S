# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# tmp[i] = sum_j A[i*n+j] * x[j]        for i in [0, m)
# y[j]   = sum_i A[i*n+j] * tmp[i]      for j in [0, n)
#
# Arguments (SysV):
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = x
#   r8  = y
#   r9  = tmp

.globl atax
.text

atax:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save args into stable registers
    movq    %rdi, %r10      # m
    movq    %rsi, %r11      # n
    movq    %rdx, %r12      # A
    movq    %rcx, %r13      # x
    movq    %r8,  %r14      # y
    movq    %r9,  %r15      # tmp

    # First zero y[0..n-1]
    xorq    %rax, %rax
.zero_y_loop:
    cmpq    %r11, %rax
    jge     .zero_y_done
    movq    $0, (%r14, %rax, 8)
    incq    %rax
    jmp     .zero_y_loop
.zero_y_done:

    # Compute tmp[i] = dot(A row i, x), for i in [0, m)
    xorq    %rbx, %rbx      # i = 0
.row_loop:
    cmpq    %r10, %rbx
    jge     .row_loop_done

    # row pointer = A + i*n*8
    movq    %rbx, %rax
    imulq   %r11, %rax
    leaq    (%r12, %rax, 8), %r9   # r9 = row pointer (A + i*n*8)

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx      # j = 0

    movq    %r11, %rdx
    andq    $-4, %rdx       # n rounded down to multiple of 4

.dot_simd_loop:
    cmpq    %rdx, %rcx
    jge     .dot_simd_done
    vmovupd (%r9, %rcx, 8), %ymm1
    vmovupd (%r13, %rcx, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .dot_simd_loop
.dot_simd_done:

    # horizontal sum of ymm0 into scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm0, %xmm3     # xmm3 = partial sum

.dot_scalar_loop:
    cmpq    %r11, %rcx
    jge     .dot_scalar_done
    vmovsd  (%r9, %rcx, 8), %xmm1
    vmovsd  (%r13, %rcx, 8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm3, %xmm3
    incq    %rcx
    jmp     .dot_scalar_loop
.dot_scalar_done:

    vmovsd  %xmm3, (%r15, %rbx, 8)  # tmp[i] = sum

    incq    %rbx
    jmp     .row_loop
.row_loop_done:

    # Compute y[j] += A[i*n+j] * tmp[i] for all i,j
    xorq    %rbx, %rbx      # i = 0
.row2_loop:
    cmpq    %r10, %rbx
    jge     .row2_loop_done

    movq    %rbx, %rax
    imulq   %r11, %rax
    leaq    (%r12, %rax, 8), %r9    # row pointer

    vmovsd  (%r15, %rbx, 8), %xmm0  # tmp[i]
    vmovddup %xmm0, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   # broadcast tmp[i] into ymm0

    xorq    %rcx, %rcx      # j = 0
    movq    %r11, %rdx
    andq    $-4, %rdx

.col_simd_loop:
    cmpq    %rdx, %rcx
    jge     .col_simd_done
    vmovupd (%r9, %rcx, 8), %ymm1
    vmovupd (%r14, %rcx, 8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r14, %rcx, 8)
    addq    $4, %rcx
    jmp     .col_simd_loop
.col_simd_done:

.col_scalar_loop:
    cmpq    %r11, %rcx
    jge     .col_scalar_done
    vmovsd  (%r9, %rcx, 8), %xmm1
    vmovsd  (%r14, %rcx, 8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14, %rcx, 8)
    incq    %rcx
    jmp     .col_scalar_loop
.col_scalar_done:

    incq    %rbx
    jmp     .row2_loop
.row2_loop_done:

    vzeroupper

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
