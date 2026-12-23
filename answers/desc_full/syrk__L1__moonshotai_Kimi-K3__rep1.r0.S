    .text
    .globl  syrk
    .type   syrk, @function

# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#
# System V AMD64:
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Computes, for 0 <= j <= i < n:
#   C[i][j] = beta * C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k]*A[j][k]
#
# Register allocation inside the function:
#   rbx = i,  r12 = j,  rbp = m*8 (A row stride in bytes)
#   r13 = m & -4 (element count covered by the 4-wide vector loop)
#   r14 = &A[i][0],  r15 = &C[i][0]
#   rax, r8, r9, r10, r11, rdx = scratch (k, row pointers)
#   xmm14 = alpha, xmm15 = beta

syrk:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vmovapd %xmm0, %xmm14             # save alpha
    vmovapd %xmm1, %xmm15             # save beta

    movq    %rsi, %rbp
    shlq    $3, %rbp                  # rbp = m * 8 (A row stride, bytes)
    movq    %rsi, %r13
    andq    $-4, %r13                 # r13 = m rounded down to multiple of 4

    xorq    %rbx, %rbx                # i = 0
    movq    %rcx, %r14                # r14 = &A[0][0]
    movq    %rdx, %r15                # r15 = &C[0][0]

.i_loop:
    cmpq    %rdi, %rbx
    jge     .done

    xorq    %r12, %r12                # j = 0

# ------------------------------------------------------------------
# Blocked loop: handle 4 columns j, j+1, j+2, j+3 at a time.
# Valid while j+3 <= i, i.e. i - j >= 3.
# ------------------------------------------------------------------
.j_block:
    movq    %rbx, %rax
    subq    %r12, %rax                # i - j
    cmpq    $3, %rax
    jl      .j_tail                   # fewer than 4 columns left

    # row pointers: rowJ_t = A + (j+t)*m
    movq    %r12, %rax
    imulq   %rbp, %rax                # j * m * 8
    leaq    (%rcx,%rax), %r9          # rowJ0
    leaq    (%r9,%rbp), %r10          # rowJ1
    leaq    (%r10,%rbp), %r11         # rowJ2
    leaq    (%r11,%rbp), %rdx         # rowJ3
    movq    %r14, %r8                 # rowI

    vxorpd  %ymm4, %ymm4, %ymm4       # acc for j
    vxorpd  %ymm5, %ymm5, %ymm5       # acc for j+1
    vxorpd  %ymm6, %ymm6, %ymm6       # acc for j+2
    vxorpd  %ymm7, %ymm7, %ymm7       # acc for j+3

    xorq    %rax, %rax                # k = 0
.k_vec4:
    cmpq    %r13, %rax
    jge     .k_vec4_done
    vmovupd (%r8,%rax,8), %ymm0       # A[i][k..k+3]
    vmulpd  (%r9,%rax,8), %ymm0, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    vmulpd  (%r10,%rax,8), %ymm0, %ymm2
    vaddpd  %ymm2, %ymm5, %ymm5
    vmulpd  (%r11,%rax,8), %ymm0, %ymm3
    vaddpd  %ymm3, %ymm6, %ymm6
    vmulpd  (%rdx,%rax,8), %ymm0, %ymm1
    vaddpd  %ymm1, %ymm7, %ymm7
    addq    $4, %rax
    jmp     .k_vec4
.k_vec4_done:

    # horizontal sums of the four accumulators
    vextractf128 $1, %ymm4, %xmm8
    vaddpd  %xmm8, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm9
    vaddsd  %xmm9, %xmm4, %xmm4

    vextractf128 $1, %ymm5, %xmm8
    vaddpd  %xmm8, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm9
    vaddsd  %xmm9, %xmm5, %xmm5

    vextractf128 $1, %ymm6, %xmm8
    vaddpd  %xmm8, %xmm6, %xmm6
    vunpckhpd %xmm6, %xmm6, %xmm9
    vaddsd  %xmm9, %xmm6, %xmm6

    vextractf128 $1, %ymm7, %xmm8
    vaddpd  %xmm8, %xmm7, %xmm7
    vunpckhpd %xmm7, %xmm7, %xmm9
    vaddsd  %xmm9, %xmm7, %xmm7

    # scalar remainder over k (m % 4 elements)
.k_rem4:
    cmpq    %rsi, %rax
    jge     .k_rem4_done
    vmovsd  (%r8,%rax,8), %xmm0
    vmulsd  (%r9,%rax,8), %xmm0, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    vmulsd  (%r10,%rax,8), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm5, %xmm5
    vmulsd  (%r11,%rax,8), %xmm0, %xmm3
    vaddsd  %xmm3, %xmm6, %xmm6
    vmulsd  (%rdx,%rax,8), %xmm0, %xmm1
    vaddsd  %xmm1, %xmm7, %xmm7
    incq    %rax
    jmp     .k_rem4
.k_rem4_done:

    # C[i][j+t] = beta*C[i][j+t] + alpha*acc_t
    vmulsd  %xmm4, %xmm14, %xmm0
    vmulsd  (%r15,%r12,8), %xmm15, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%r12,8)

    vmulsd  %xmm5, %xmm14, %xmm0
    vmulsd  8(%r15,%r12,8), %xmm15, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%r15,%r12,8)

    vmulsd  %xmm6, %xmm14, %xmm0
    vmulsd  16(%r15,%r12,8), %xmm15, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 16(%r15,%r12,8)

    vmulsd  %xmm7, %xmm14, %xmm0
    vmulsd  24(%r15,%r12,8), %xmm15, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, 24(%r15,%r12,8)

    addq    $4, %r12
    jmp     .j_block

# ------------------------------------------------------------------
# Tail loop: remaining columns j <= i, one at a time.
# ------------------------------------------------------------------
.j_tail:
    cmpq    %rbx, %r12
    jg      .row_end                  # done when j > i

    movq    %r12, %rax
    imulq   %rbp, %rax                # j * m * 8
    leaq    (%rcx,%rax), %r9          # rowJ
    movq    %r14, %r8                 # rowI

    vxorpd  %ymm4, %ymm4, %ymm4
    xorq    %rax, %rax                # k = 0
.k_vec1:
    cmpq    %r13, %rax
    jge     .k_vec1_done
    vmovupd (%r8,%rax,8), %ymm0
    vmulpd  (%r9,%rax,8), %ymm0, %ymm1
    vaddpd  %ymm1, %ymm4, %ymm4
    addq    $4, %rax
    jmp     .k_vec1
.k_vec1_done:

    vextractf128 $1, %ymm4, %xmm8
    vaddpd  %xmm8, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm9
    vaddsd  %xmm9, %xmm4, %xmm4

.k_rem1:
    cmpq    %rsi, %rax
    jge     .k_rem1_done
    vmovsd  (%r8,%rax,8), %xmm0
    vmulsd  (%r9,%rax,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4
    incq    %rax
    jmp     .k_rem1
.k_rem1_done:

    vmulsd  %xmm4, %xmm14, %xmm0
    vmulsd  (%r15,%r12,8), %xmm15, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15,%r12,8)

    incq    %r12
    jmp     .j_tail

.row_end:
    addq    %rbp, %r14                # next row of A
    movq    %rdi, %rax
    shlq    $3, %rax
    addq    %rax, %r15                # next row of C (n*8 bytes)
    incq    %rbx
    jmp     .i_loop

.done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
