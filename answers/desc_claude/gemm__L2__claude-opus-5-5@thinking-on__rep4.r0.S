# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V arguments:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# For each row i of C, the routine first scales the row by beta.
# It then adds alpha*A[i,k] * B[k,:] for each k.
# The inner loop handles 4 doubles at a time with AVX, plus a scalar tail.

        .text
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        vbroadcastsd %xmm0, %ymm2          # ymm2 = alpha (all lanes)
        vbroadcastsd %xmm1, %ymm3          # ymm3 = beta  (all lanes)

        movq    %rsi, %r10
        andq    $-4, %r10                  # r10 = nj rounded down to multiple of 4

        leaq    0(,%rsi,8), %r15           # r15 = row stride of C/B in bytes (nj*8)
        leaq    0(,%rdx,8), %rbx           # rbx = row stride of A in bytes (nk*8)

        movq    %rcx, %r11                 # r11 = current C row
        movq    %r8, %r12                  # r12 = current A row
        movq    %rdi, %rdi                 # i counter = ni (count down)

.Li_loop:
        # ---- C[i,:] *= beta ----
        xorq    %rax, %rax
        cmpq    %r10, %rax
        jge     .Lbeta_tail
.Lbeta_vec:
        vmulpd  (%r11,%rax,8), %ymm3, %ymm4
        vmovupd %ymm4, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jl      .Lbeta_vec
.Lbeta_tail:
        cmpq    %rsi, %rax
        jge     .Lbeta_done
.Lbeta_scalar:
        vmulsd  (%r11,%rax,8), %xmm3, %xmm4
        vmovsd  %xmm4, (%r11,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jl      .Lbeta_scalar
.Lbeta_done:

        # ---- for k: C[i,:] += (alpha*A[i,k]) * B[k,:] ----
        movq    %r9, %r13                  # r13 = B row k
        xorq    %r14, %r14                 # k = 0
.Lk_loop:
        vmulsd  (%r12,%r14,8), %xmm2, %xmm6    # a = alpha * A[i,k]
        vbroadcastsd %xmm6, %ymm6

        xorq    %rax, %rax
        cmpq    %r10, %rax
        jge     .Lj_tail
.Lj_vec:
        vmulpd  (%r13,%rax,8), %ymm6, %ymm7
        vaddpd  (%r11,%rax,8), %ymm7, %ymm7
        vmovupd %ymm7, (%r11,%rax,8)
        addq    $4, %rax
        cmpq    %r10, %rax
        jl      .Lj_vec
.Lj_tail:
        cmpq    %rsi, %rax
        jge     .Lj_done
.Lj_scalar:
        vmulsd  (%r13,%rax,8), %xmm6, %xmm7
        vaddsd  (%r11,%rax,8), %xmm7, %xmm7
        vmovsd  %xmm7, (%r11,%rax,8)
        incq    %rax
        cmpq    %rsi, %rax
        jl      .Lj_scalar
.Lj_done:
        addq    %r15, %r13                 # next B row
        incq    %r14
        cmpq    %rdx, %r14
        jl      .Lk_loop

        addq    %r15, %r11                 # next C row
        addq    %rbx, %r12                 # next A row
        decq    %rdi
        jnz     .Li_loop

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
