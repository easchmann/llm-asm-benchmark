# -----------------------------------------------------------------------
#  void gesummv(long n, double alpha, double beta,
#               const double *A, const double *B,
#               double *tmp, const double *x, double *y);
#
#  System V AMD64 ABI args:
#       rdi = n  |  xmm0 = alpha
#       rsi = A  |  xmm1 = beta
#       rdx = B
#       rcx = tmp
#       r8  = x
#       r9  = y
#
#  A,B are n x n, row-major: A[i][j] = A[i*n + j]
#
#      for each row i:
#          tmp[i] = sum_j A[i][j]*x[j]
#          y[i]   = sum_j B[i][j]*x[j]
#          y[i]   = alpha*tmp[i] + beta*y[i]
#
#  Vectorised with AVX (256-bit) / AVX2 broadcasts; no FMA is used so the
#  rounding of every product and every add is a single (IEEE) round, just
#  like the scalar reference.  All registers used are caller-saved, so the
#  function is a pure leaf that needs no stack frame.
# -----------------------------------------------------------------------

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        vbroadcastsd    %xmm0, %ymm12           # ymm12 = alpha {x4}
        vbroadcastsd    %xmm1, %ymm13           # ymm13 = beta  {x4}

        movq    %rsi, %r10                      # r10 = cursor into A
        movq    %rdx, %r11                      # r11 = cursor into B
        movq    %rdi, %rsi                      # rsi = n (inner limit)
        movq    %rdi, %rdx                      # rdx = row counter

# ------------------- one row -------------------------------------------
.Lrow:
        xorl    %edi, %edi                      # j = 0

        # accumulator banks for this row
        vxorpd  %ymm0,  %ymm0,  %ymm0
        vxorpd  %ymm1,  %ymm1,  %ymm1
        vxorpd  %ymm2,  %ymm2,  %ymm2
        vxorpd  %ymm3,  %ymm3,  %ymm3
        vxorpd  %ymm8,  %ymm8,  %ymm8
        vxorpd  %ymm9,  %ymm9,  %ymm9
        vxorpd  %ymm10, %ymm10, %ymm10
        vxorpd  %ymm11, %ymm11, %ymm11

        # ----- main kernel: 16 doubles per iteration (4 ymm chunks) -----
        movq    %rsi, %rax
        shrq    $4, %rax                        # rax = n >> 4
        testq   %rax, %rax
        jz      .Ldo4

.Lloop16:
        vmovupd (%r8,%rdi,8),    %ymm4
        vmovupd 32(%r8,%rdi,8),  %ymm5
        vmovupd 64(%r8,%rdi,8),  %ymm6
        vmovupd 96(%r8,%rdi,8),  %ymm7

        vmulpd  (%r10,%rdi,8),   %ymm4, %ymm14
        vaddpd  %ymm14, %ymm0,  %ymm0
        vmulpd  32(%r10,%rdi,8), %ymm5, %ymm15
        vaddpd  %ymm15, %ymm1,  %ymm1
        vmulpd  64(%r10,%rdi,8), %ymm6, %ymm14
        vaddpd  %ymm14, %ymm2,  %ymm2
        vmulpd  96(%r10,%rdi,8), %ymm7, %ymm15
        vaddpd  %ymm15, %ymm3,  %ymm3

        vmulpd  (%r11,%rdi,8),   %ymm4, %ymm14
        vaddpd  %ymm14, %ymm8,  %ymm8
        vmulpd  32(%r11,%rdi,8), %ymm5, %ymm15
        vaddpd  %ymm15, %ymm9,  %ymm9
        vmulpd  64(%r11,%rdi,8), %ymm6, %ymm14
        vaddpd  %ymm14, %ymm10, %ymm10
        vmulpd  96(%r11,%rdi,8), %ymm7, %ymm15
        vaddpd  %ymm15, %ymm11, %ymm11

        addq    $16, %rdi
        decq    %rax
        jnz     .Lloop16

        # ----- remaining 4-wide chunks (0..3 of them) -------------------
.Ldo4:
        vxorpd  %ymm14, %ymm14, %ymm14          # A remainder acc
        vxorpd  %ymm15, %ymm15, %ymm15          # B remainder acc

        movq    %rsi, %rax
        subq    %rdi, %rax
        shrq    $2, %rax
        testq   %rax, %rax
        jz      .Ldo1

.Lloop4:
        vmovupd (%r8,%rdi,8),   %ymm4
        vmulpd  (%r10,%rdi,8),  %ymm4, %ymm5
        vaddpd  %ymm5, %ymm14, %ymm14
        vmulpd  (%r11,%rdi,8),  %ymm4, %ymm5
        vaddpd  %ymm5, %ymm15, %ymm15
        addq    $4, %rdi
        decq    %rax
        jnz     .Lloop4

        # ----- scalar tail (0..3 elements) ------------------------------
.Ldo1:
        cmpq    %rsi, %rdi
        jge     .Lendrow

.Lloop1:
        vmovsd  (%r8,%rdi,8),   %xmm4
        vmulsd  (%r10,%rdi,8),  %xmm4, %xmm5
        vaddsd  %xmm5, %xmm14, %xmm14
        vmulsd  (%r11,%rdi,8),  %xmm4, %xmm5
        vaddsd  %xmm5, %xmm15, %xmm15
        incq    %rdi
        cmpq    %rsi, %rdi
        jl      .Lloop1

        # ----- horizontal reduction and row output ----------------------
.Lendrow:
        # totalA  -> xmm0
        vaddpd  %ymm1,  %ymm0,  %ymm0
        vaddpd  %ymm3,  %ymm2,  %ymm2
        vaddpd  %ymm2,  %ymm0,  %ymm0
        vaddpd  %ymm14, %ymm0,  %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0             # xmm0 = sum_A

        # totalB  -> xmm8
        vaddpd  %ymm9,  %ymm8,  %ymm8
        vaddpd  %ymm11, %ymm10, %ymm10
        vaddpd  %ymm10, %ymm8,  %ymm8
        vaddpd  %ymm15, %ymm8,  %ymm8
        vextractf128 $1, %ymm8, %xmm9
        vaddpd  %xmm9, %xmm8, %xmm8
        vunpckhpd %xmm8, %xmm8, %xmm9
        vaddsd  %xmm9, %xmm8, %xmm8             # xmm8 = sum_B

        vmovsd  %xmm0, (%rcx)                   # tmp[i] = sum_A
        vmulsd  %xmm12, %xmm0, %xmm0            # alpha * tmp[i]
        vmulsd  %xmm13, %xmm8, %xmm8            # beta  * sum_B
        vaddsd  %xmm8, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)                    # y[i]

        # ----- next row ------------------------------------------------
        addq    $8, %rcx                        # tmp++
        addq    $8, %r9                         # y++
        leaq    (%r10,%rsi,8), %r10             # A += n
        leaq    (%r11,%rsi,8), %r11             # B += n
        decq    %rdx
        jnz     .Lrow

        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
