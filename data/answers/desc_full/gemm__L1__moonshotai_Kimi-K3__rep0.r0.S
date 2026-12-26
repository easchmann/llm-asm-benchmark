# gemm.S -- x86-64 System V implementation of
#   void gemm(long ni, long nj, long nk,
#             double alpha, double beta,
#             double *C, const double *A, const double *B)
#
# Argument registers:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# Computes, for each row i:
#   C[i][:] *= beta
#   for k:  C[i][:] += (alpha * A[i][k]) * B[k][:]
#
# The inner loop over j is vectorized with 256-bit AVX (4 doubles/vector),
# with a 16-wide unrolled main loop plus 4-wide and scalar tails.

    .text
    .globl  gemm
    .type   gemm, @function
gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi          # ni <= 0 ?
    jle     .Ldone
    testq   %rsi, %rsi          # nj <= 0 ?
    jle     .Ldone

    movq    %rsi, %r12          # r12 = nj rounded down to multiple of 4
    andq    $-4, %r12
    movq    %rsi, %r15          # r15 = nj rounded down to multiple of 16
    andq    $-16, %r15

    vbroadcastsd %xmm1, %ymm4   # ymm4 = { beta, beta, beta, beta }

    movq    %rcx, %r10          # r10 = &C[i][0]
    movq    %r8,  %r11          # r11 = &A[i][0]
    xorq    %rbx, %rbx          # rbx = i

.Li_loop:
    # ---------------- C[i][:] *= beta ----------------
    xorq    %rax, %rax          # rax = j
.Lbeta4:
    cmpq    %r12, %rax
    jae     .Lbeta1
    vmovupd (%r10,%rax,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r10,%rax,8)
    addq    $4, %rax
    jmp     .Lbeta4
.Lbeta1:
    cmpq    %rsi, %rax
    jae     .Lbeta_done
    vmovsd  (%r10,%rax,8), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm5, (%r10,%rax,8)
    incq    %rax
    jmp     .Lbeta1
.Lbeta_done:

    # ---------------- for k: C[i][:] += alpha*A[i][k]*B[k][:] ----------------
    movq    %rdx, %rbp          # rbp = remaining k count
    testq   %rbp, %rbp
    jle     .Lnext_row
    movq    %r9,  %r13          # r13 = &B[k][0]
    movq    %r11, %r14          # r14 = &A[i][k]
.Lk_loop:
    vmovsd  (%r14), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2         # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2           # ymm2 = 4 copies of it

    xorq    %rax, %rax
.Lupd16:                                # 16 doubles per iteration
    cmpq    %r15, %rax
    jae     .Lupd4
    vmovupd   (%r13,%rax,8), %ymm6
    vmovupd 32(%r13,%rax,8), %ymm7
    vmovupd 64(%r13,%rax,8), %ymm8
    vmovupd 96(%r13,%rax,8), %ymm9
    vmulpd  %ymm2, %ymm6, %ymm6
    vmulpd  %ymm2, %ymm7, %ymm7
    vmulpd  %ymm2, %ymm8, %ymm8
    vmulpd  %ymm2, %ymm9, %ymm9
    vmovupd   (%r10,%rax,8), %ymm5
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5,   (%r10,%rax,8)
    vmovupd 32(%r10,%rax,8), %ymm5
    vaddpd  %ymm7, %ymm5, %ymm5
    vmovupd %ymm5, 32(%r10,%rax,8)
    vmovupd 64(%r10,%rax,8), %ymm5
    vaddpd  %ymm8, %ymm5, %ymm5
    vmovupd %ymm5, 64(%r10,%rax,8)
    vmovupd 96(%r10,%rax,8), %ymm5
    vaddpd  %ymm9, %ymm5, %ymm5
    vmovupd %ymm5, 96(%r10,%rax,8)
    addq    $16, %rax
    jmp     .Lupd16
.Lupd4:                                 # 4 doubles per iteration
    cmpq    %r12, %rax
    jae     .Lupd1
    vmovupd (%r13,%rax,8), %ymm6
    vmulpd  %ymm2, %ymm6, %ymm6
    vmovupd (%r10,%rax,8), %ymm5
    vaddpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%r10,%rax,8)
    addq    $4, %rax
    jmp     .Lupd4
.Lupd1:                                 # scalar tail
    cmpq    %rsi, %rax
    jae     .Lupd_done
    vmovsd  (%r13,%rax,8), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vmovsd  (%r10,%rax,8), %xmm5
    vaddsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r10,%rax,8)
    incq    %rax
    jmp     .Lupd1
.Lupd_done:
    addq    $8, %r14                    # &A[i][k+1]
    leaq    (%r13,%rsi,8), %r13         # &B[k+1][0]
    decq    %rbp
    jnz     .Lk_loop

.Lnext_row:
    leaq    (%r10,%rsi,8), %r10         # &C[i+1][0]
    leaq    (%r11,%rdx,8), %r11         # &A[i+1][0]
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   gemm, .-gemm

    .section .note.GNU-stack,"",@progbits
