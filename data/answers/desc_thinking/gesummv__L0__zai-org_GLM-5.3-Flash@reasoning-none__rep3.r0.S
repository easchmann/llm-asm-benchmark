# ---------------------------------------------------------------------------
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64 argument placement:
#   rdi = n   | xmm0 = alpha
#   rsi = A   | xmm1 = beta
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y
#
# Per row i:
#   tmp[i] = sum_j A[i*n+j] * x[j]
#   y[i]   = alpha * tmp[i] + beta * (sum_j B[i*n+j] * x[j])
#
# A/B row pointers simply march through memory row by row; the x pointer
# restarts at its base for every row.
# ---------------------------------------------------------------------------

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        pushq   %rbx

        movq    %rdx, %rbx              # rbx = B row pointer (marches through B)
        movq    %r8,  %rdx              # rdx = x element pointer (reset per row)
        movq    %rdi, %rax              # rax = remaining rows

        testq   %rax, %rax
        je      .Ldone

        .p2align 4
.Lrow_loop:
        # zero the accumulators for this row
        vpxor   %ymm2, %ymm2, %ymm2     # 4-lane accumulator for A row
        vpxor   %ymm3, %ymm3, %ymm3     # 4-lane accumulator for B row
        vpxor   %xmm4, %xmm4, %xmm4     # scalar accumulator for A row tail
        vpxor   %xmm5, %xmm5, %xmm5     # scalar accumulator for B row tail

        # x is re-read from its beginning for every row
        movq    %r8,  %rdx

        # number of 4-wide chunks: n >> 2
        movq    %rdi, %r10
        shrq    $2,   %r10
        je      .Ltail

        .p2align 4
.Lvec_loop:
        vmovupd (%rdx), %ymm6           # x[j..j+3]
        vmulpd  (%rsi), %ymm6, %ymm7    # A[i][j..j+3] * x[j..j+3]
        vaddpd  %ymm7,  %ymm2, %ymm2    # accA += product
        vmulpd  (%rbx), %ymm6, %ymm7    # B[i][j..j+3] * x[j..j+3]
        vaddpd  %ymm7,  %ymm3, %ymm3    # accB += product
        addq    $32,  %rsi
        addq    $32,  %rbx
        addq    $32,  %rdx
        decq    %r10
        jne     .Lvec_loop

.Ltail:
        # leftover columns: n & 3
        movq    %rdi, %r11
        andq    $3,   %r11
        je      .Lcombine

        .p2align 4
.Ltail_loop:
        vmovsd  (%rdx), %xmm6           # x[j]
        vmovsd  (%rsi), %xmm7           # A[i][j]
        vmulsd  %xmm6,  %xmm7, %xmm7
        vaddsd  %xmm7,  %xmm4, %xmm4
        vmovsd  (%rbx), %xmm7           # B[i][j]
        vmulsd  %xmm6,  %xmm7, %xmm7
        vaddsd  %xmm7,  %xmm5, %xmm5
        addq    $8,   %rsi
        addq    $8,   %rbx
        addq    $8,   %rdx
        decq    %r11
        jne     .Ltail_loop

.Lcombine:
        # sA = horizontal sum of the 4 A-partial sums + scalar A tail sum
        vextractf128 $1,  %ymm2, %xmm9
        vaddpd  %xmm2,  %xmm9,  %xmm9
        vhaddpd %xmm9,  %xmm9,  %xmm9
        vaddsd  %xmm4,  %xmm9,  %xmm9

        # sB = horizontal sum of the 4 B-partial sums + scalar B tail sum
        vextractf128 $1,  %ymm3, %xmm10
        vaddpd  %xmm3,  %xmm10, %xmm10
        vhaddpd %xmm10, %xmm10, %xmm10
        vaddsd  %xmm5,  %xmm10, %xmm10

        # tmp[i] = sA
        vmovsd  %xmm9,  (%rcx)
        addq    $8,   %rcx

        # y[i] = alpha * tmp[i] + beta * sB
        vmulsd  %xmm0,  %xmm9,  %xmm9
        vmulsd  %xmm1,  %xmm10, %xmm10
        vaddsd  %xmm10, %xmm9,  %xmm9
        vmovsd  %xmm9,  (%r9)
        addq    $8,   %r9

        decq    %rax
        jne     .Lrow_loop

.Ldone:
        vzeroupper
        popq    %rbx
        ret

        .size   gesummv, .-gesummv
        .section .note.GNU-stack,"",@progbits
