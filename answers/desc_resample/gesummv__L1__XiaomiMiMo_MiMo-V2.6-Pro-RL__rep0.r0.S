# ---------------------------------------------------------------------------
# gesummv --  y[i] = alpha * sum_j A[i][j]*x[j]  +  beta * sum_j B[i][j]*x[j]
#
# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y);
#
# A and B are n x n row-major matrices, x/tmp/y have n elements.
# y is output only: it is never read (it is written as sum_B first and then
# overwritten with alpha*tmp[i] + beta*sum_B).
#
# System V AMD64 register allocation
#   %rdi  = n  (used as the remaining-rows counter)
#   %xmm0 = alpha            (kept untouched for the whole function)
#   %xmm1 = beta             (kept untouched for the whole function)
#   %rsi  = A  -> running pointer into the current A row
#   %rdx  = B  -> running pointer into the current B row
#   %rcx  = tmp -> &tmp[i]             (advanced by 8 each row)
#   %r8   = x  (base address, unchanged)
#   %r9   = y  -> &y[i]                (advanced by 8 each row)
#   %r10  = x + 8*n (past-the-end pointer of x)
#   %r11  = running pointer into x for the current row
#   %rax  = scratch
#
# Vector accumulators (4 doubles each):
#   %ymm2/%ymm3 = partial sums of A[i][j]*x[j] (lane groups 0..3 / 4..7 of
#                 each 8-element chunk)
#   %ymm4/%ymm5 = the same for B[i][j]*x[j]
#   %xmm12/%xmm13 = scalar sums for the (0..3 element) tail of a row
#
# Uses only SSE2/AVX/AVX2 instructions, calls nothing, uses no stack.
# ---------------------------------------------------------------------------
        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        test    %rdi, %rdi
        jle     .Lexit

        lea     (%r8,%rdi,8), %r10          # %r10 = end of x

# -------------------------- one row ---------------------------------------
        .p2align 4
.Lrow:
        vxorpd  %ymm2,  %ymm2,  %ymm2       # A accumulators
        vxorpd  %ymm3,  %ymm3,  %ymm3
        vxorpd  %ymm4,  %ymm4,  %ymm4       # B accumulators
        vxorpd  %ymm5,  %ymm5,  %ymm5
        vxorpd  %xmm12, %xmm12, %xmm12      # scalar tail accumulators
        vxorpd  %xmm13, %xmm13, %xmm13
        mov     %r8, %r11                   # restart on x

# ---------------- 8 elements per iteration --------------------------------
        .p2align 4
.Lvec8:
        lea     64(%r11), %rax
        cmp     %r10, %rax
        ja      .Lvec4                      # fewer than 8 left

        vmovupd (%rsi),     %ymm6
        vmovupd 32(%rsi),   %ymm7
        vmovupd (%rdx),     %ymm8
        vmovupd 32(%rdx),   %ymm9
        vmovupd (%r11),     %ymm10
        vmovupd 32(%r11),   %ymm11

        vmulpd  %ymm10, %ymm6, %ymm6        # A[i][j]   * x[j]
        vmulpd  %ymm11, %ymm7, %ymm7
        vmulpd  %ymm10, %ymm8, %ymm8        # B[i][j]   * x[j]
        vmulpd  %ymm11, %ymm9, %ymm9

        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        vaddpd  %ymm8, %ymm4, %ymm4
        vaddpd  %ymm9, %ymm5, %ymm5

        add     $64, %r11
        add     $64, %rsi
        add     $64, %rdx
        jmp     .Lvec8

# ---------------- 4 elements ----------------------------------------------
        .p2align 4
.Lvec4:
        lea     32(%r11), %rax
        cmp     %r10, %rax
        ja      .Lscalar                    # fewer than 4 left

        vmovupd (%rsi),   %ymm6
        vmovupd (%rdx),   %ymm8
        vmovupd (%r11),   %ymm10
        vmulpd  %ymm10, %ymm6, %ymm6
        vmulpd  %ymm10, %ymm8, %ymm8
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm8, %ymm4, %ymm4

        add     $32, %r11
        add     $32, %rsi
        add     $32, %rdx

# ---------------- scalar tail (0..3 elements) -----------------------------
.Lscalar:
        cmp     %r10, %r11
        jge     .Lreduce
        vmovsd  (%rsi), %xmm6
        vmovsd  (%rdx), %xmm8
        vmovsd  (%r11), %xmm10
        vmulsd  %xmm10, %xmm6, %xmm6
        vmulsd  %xmm10, %xmm8, %xmm8
        vaddsd  %xmm6, %xmm12, %xmm12
        vaddsd  %xmm8, %xmm13, %xmm13
        add     $8, %r11
        add     $8, %rsi
        add     $8, %rdx
        jmp     .Lscalar

# ---------------- horizontal reductions and store -------------------------
.Lreduce:
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm4, %ymm4

        vextractf128 $1, %ymm2, %xmm6       # sum A
        vaddpd  %xmm6, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm7
        vaddsd  %xmm7, %xmm2, %xmm2
        vaddsd  %xmm12, %xmm2, %xmm2        # + tail

        vextractf128 $1, %ymm4, %xmm6       # sum B
        vaddpd  %xmm6, %xmm4, %xmm4
        vunpckhpd %xmm4, %xmm4, %xmm7
        vaddsd  %xmm7, %xmm4, %xmm4
        vaddsd  %xmm13, %xmm4, %xmm4        # + tail

        vmovsd  %xmm2, (%rcx)               # tmp[i] = sum A
        vmulsd  %xmm2, %xmm0, %xmm2         # alpha * tmp[i]
        vmulsd  %xmm4, %xmm1, %xmm4         # beta  * sum B
        vaddsd  %xmm4, %xmm2, %xmm2
        vmovsd  %xmm2, (%r9)                # y[i] = alpha*tmp[i] + beta*sumB

        add     $8, %rcx
        add     $8, %r9
        dec     %rdi
        jnz     .Lrow

.Lexit:
        vzeroupper
        ret

        .size   gesummv, .-gesummv
        .section .note.GNU-stack,"",@progbits
