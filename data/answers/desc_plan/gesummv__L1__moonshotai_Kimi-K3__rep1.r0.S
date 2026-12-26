# gesummv.S -- x86-64 (AVX) implementation
#
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# for each row i:
#     tmp[i] = sum_j A[i][j] * x[j]
#     y[i]   = sum_j B[i][j] * x[j]
#     y[i]   = alpha * tmp[i] + beta * y[i]
#
# System V AMD64 argument mapping:
#   rdi  = n
#   xmm0 = alpha          (read-only throughout)
#   xmm1 = beta           (read-only throughout)
#   rsi  = A              (advanced row by row)
#   rdx  = B              (advanced row by row)
#   rcx  = tmp            (fixed base)
#   r8   = x              (fixed base)
#   r9   = y              (fixed base)
#
# Internal register use:
#   r11  = n*8            row stride = full row length in bytes
#   r12  = r11 & -64      bytes covered by the 8-wide loop (callee-saved)
#   rax  = i              row index
#   r10  = j*8            byte offset within the current row
#   ymm2/ymm4 = vector accumulators for A  (merged at row end)
#   ymm3/ymm5 = vector accumulators for B  (merged at row end)
#   ymm6/ymm9 = x chunk loads
#   ymm7/ymm14 = A chunk loads
#   ymm8/ymm15 = B chunk loads
#   xmm10 = scalar sumA, xmm13 = scalar sumB, xmm11 = reduction scratch
#   xmm14/xmm15 = scalar temps in the tail loop
#
# If FMA3 is known to be available, each vmulpd+vaddpd pair can be
# replaced by a single vfmadd231pd (not done here: AVX2 does not
# formally imply FMA3).

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    pushq   %r12                    # only callee-saved register we touch

    movq    %rdi, %r11
    shlq    $3, %r11                # r11 = n * 8 (row stride in bytes)
    movq    %r11, %r12
    andq    $-64, %r12              # r12 = bytes handled by 8-wide loop

    xorl    %eax, %eax              # i = 0
    testq   %rdi, %rdi
    jle     .Ldone                  # (contract says n >= 1; be safe anyway)

.Lrow:
    # ---- per-row setup: clear accumulators, reset column offset ----
    vxorpd  %ymm2, %ymm2, %ymm2     # accA0
    vxorpd  %ymm3, %ymm3, %ymm3     # accB0
    vxorpd  %ymm4, %ymm4, %ymm4     # accA1
    vxorpd  %ymm5, %ymm5, %ymm5     # accB1
    xorl    %r10d, %r10d            # byte offset in row = 0

    # ---- main inner loop: 8 doubles per iteration ----
    # loads x once per chunk and feeds both A-row and B-row dot products
.Lvec8:
    cmpq    %r12, %r10
    jae     .Lvec8_done
    vmovupd   (%r8,%r10),  %ymm6    # x[j+0..j+3]
    vmovupd 32(%r8,%r10),  %ymm9    # x[j+4..j+7]
    vmovupd   (%rsi,%r10), %ymm7    # A[i][j+0..j+3]
    vmovupd 32(%rsi,%r10), %ymm14   # A[i][j+4..j+7]
    vmovupd   (%rdx,%r10), %ymm8    # B[i][j+0..j+3]
    vmovupd 32(%rdx,%r10), %ymm15   # B[i][j+4..j+7]
    vmulpd  %ymm6,  %ymm7,  %ymm7
    vaddpd  %ymm7,  %ymm2,  %ymm2   # accA0 += A0 * x0
    vmulpd  %ymm6,  %ymm8,  %ymm8
    vaddpd  %ymm8,  %ymm3,  %ymm3   # accB0 += B0 * x0
    vmulpd  %ymm9,  %ymm14, %ymm14
    vaddpd  %ymm14, %ymm4,  %ymm4   # accA1 += A1 * x1
    vmulpd  %ymm9,  %ymm15, %ymm15
    vaddpd  %ymm15, %ymm5,  %ymm5   # accB1 += B1 * x1
    addq    $64, %r10
    jmp     .Lvec8
.Lvec8_done:

    # ---- optional 4-wide step: taken iff a 4-element block remains ----
    # after the 8-wide loop, (n mod 8) elements remain in 0..7;
    # a full 4-block remains exactly when bit 2 of n is set (loop invariant)
    testl   $4, %edi
    jz      .Lno_vec4
    vmovupd (%r8,%r10),  %ymm6      # x[j..j+3]
    vmovupd (%rsi,%r10), %ymm7      # A[i][j..j+3]
    vmovupd (%rdx,%r10), %ymm8      # B[i][j..j+3]
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2     # accA0 += A * x
    vmulpd  %ymm6, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm3, %ymm3     # accB0 += B * x
    addq    $32, %r10
.Lno_vec4:

    # ---- merge the two accumulator pairs ----
    vaddpd  %ymm4, %ymm2, %ymm2     # full accA
    vaddpd  %ymm5, %ymm3, %ymm3     # full accB

    # ---- horizontal reduce accA -> xmm10 (sumA) ----
    vextractf128 $1, %ymm2, %xmm10
    vaddpd  %xmm2, %xmm10, %xmm10   # low+high 128-bit halves
    vunpckhpd %xmm10, %xmm10, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10  # xmm10 = sumA (scalar)

    # ---- horizontal reduce accB -> xmm13 (sumB) ----
    vextractf128 $1, %ymm3, %xmm13
    vaddpd  %xmm3, %xmm13, %xmm13
    vunpckhpd %xmm13, %xmm13, %xmm11
    vaddsd  %xmm11, %xmm13, %xmm13  # xmm13 = sumB (scalar)

    # ---- scalar tail: 0..3 remaining elements ----
.Ltail:
    cmpq    %r11, %r10
    jae     .Ltail_done
    vmovsd  (%r8,%r10),  %xmm14     # x[j]
    vmovsd  (%rsi,%r10), %xmm15     # A[i][j]
    vmulsd  %xmm14, %xmm15, %xmm15
    vaddsd  %xmm15, %xmm10, %xmm10  # sumA += A[i][j] * x[j]
    vmovsd  (%rdx,%r10), %xmm15     # B[i][j]
    vmulsd  %xmm14, %xmm15, %xmm15
    vaddsd  %xmm15, %xmm13, %xmm13  # sumB += B[i][j] * x[j]
    addq    $8, %r10
    jmp     .Ltail
.Ltail_done:

    # ---- row epilogue: tmp[i], y[i] ----
    vmovsd  %xmm10, (%rcx,%rax,8)   # tmp[i] = sumA (raw, pre-scaling)
    vmulsd  %xmm0, %xmm10, %xmm10   # alpha * sumA
    vmulsd  %xmm1, %xmm13, %xmm13   # beta  * sumB
    vaddsd  %xmm13, %xmm10, %xmm10  # alpha*sumA + beta*sumB
    vmovsd  %xmm10, (%r9,%rax,8)    # y[i]

    # ---- advance to next row ----
    addq    %r11, %rsi              # A += n elements
    addq    %r11, %rdx              # B += n elements
    addq    $1, %rax                # i++
    cmpq    %rdi, %rax
    jb      .Lrow

.Ldone:
    popq    %r12
    vzeroupper                      # avoid SSE/AVX transition penalty for caller
    ret
    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
