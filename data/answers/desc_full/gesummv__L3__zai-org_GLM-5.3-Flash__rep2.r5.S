# ---------------------------------------------------------------------------
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
#   y[i] = alpha * (A*x)[i] + beta * (B*x)[i]
#
# For each row i, walk columns j computing two dot products simultaneously:
#   sumA_j = A[i][j] * x[j]  (YMM0/YMM3 accumulators)
#   sumB_j = B[i][j] * x[j]  (YMM4/YMM5 accumulators)
# then  y[i] = alpha*sumA + beta*sumB   (tmp[] is not required)
#
# System V register map on entry:
#   n  -> rdi     alpha -> xmm0
#   A  -> rsi     beta  -> xmm1
#   B  -> rdx
#   tmp-> rcx     x -> r8     y -> r9
# ---------------------------------------------------------------------------
        .text
        .globl  gesummv
        .p2align 4
gesummv:
        push    %rbx
        push    %rbp
        mov     %rdi, %rbx              # rbx = n
        mov     %r9,  %rbp              # rbp = walking y pointer
        vmovsd  %xmm0, %xmm8            # xmm8 = alpha (kept for whole run)
        vmovsd  %xmm1, %xmm9            # xmm9 = beta  (kept for whole run)
        lea     0(,%rbx,8), %r10        # r10 = 8*n : row stride in bytes
        xor     %edi, %edi              # rdi = row index i
.Lrow:
        vxorpd  %ymm0, %ymm0, %ymm0     # accA0 = 0
        vxorpd  %ymm3, %ymm3, %ymm3     # accA1 = 0 (independent accumulator)
        vxorpd  %ymm4, %ymm4, %ymm4     # accB0 = 0
        vxorpd  %ymm5, %ymm5, %ymm5     # accB1 = 0 (independent accumulator)
        xor     %ecx, %ecx              # rcx = byte offset within row
        mov     %r10, %r9
        and     $-64, %r9               # bytes covered by the 64-byte loop
.Lv8:                                   # ---- 8 doubles per iteration ----
        cmp     %r9, %rcx
        jae     .Lv4
        vmovupd (%rsi,%rcx), %ymm1      # A[i][j .. j+3]
        vmovupd (%rdx,%rcx), %ymm6      # B[i][j .. j+3]
        vmovupd (%r8,%rcx),  %ymm2      # x[j .. j+3]
        vfmadd231pd %ymm2, %ymm1, %ymm0 # accA0 += Arow * x
        vfmadd231pd %ymm2, %ymm6, %ymm4 # accB0 += Brow * x
        vmovupd 32(%rsi,%rcx), %ymm1    # A[i][j+4 .. j+7]
        vmovupd 32(%rdx,%rcx), %ymm6    # B[i][j+4 .. j+7]
        vmovupd 32(%r8,%rcx),  %ymm2    # x[j+4 .. j+7]
        vfmadd231pd %ymm2, %ymm1, %ymm3 # accA1 += Arow * x
        vfmadd231pd %ymm2, %ymm6, %ymm5 # accB1 += Brow * x
        add     $64, %rcx
        jmp     .Lv8
.Lv4:                                   # ---- 4 doubles per iteration ----
        mov     %r10, %r9
        and     $-32, %r9               # bytes covered by the 32-byte loop
.Lv4l:
        cmp     %r9, %rcx
        jae     .Lsc
        vmovupd (%rsi,%rcx), %ymm1
        vmovupd (%rdx,%rcx), %ymm6
        vmovupd (%r8,%rcx),  %ymm2
        vfmadd231pd %ymm2, %ymm1, %ymm0
        vfmadd231pd %ymm2, %ymm6, %ymm4
        add     $32, %rcx
        jmp     .Lv4l
.Lsc:                                   # ---- scalar tail, 1 double at a time --
        cmp     %r10, %rcx
        jae     .Lfin
        vmovsd  (%rsi,%rcx), %xmm1      # A[i][j]
        vmovsd  (%rdx,%rcx), %xmm6      # B[i][j]
        vmovsd  (%r8,%rcx),  %xmm2      # x[j]
        vfmadd231sd %xmm2, %xmm1, %xmm0 # touches lane 0 only, upper lanes intact
        vfmadd231sd %xmm2, %xmm6, %xmm4
        add     $8, %rcx
        jmp     .Lsc
.Lfin:                                  # ---- horizontal sums + combine ----
        vaddpd  %ymm3, %ymm0, %ymm0     # accA0 += accA1 (elementwise)
        vextractf128 $1, %ymm0, %xmm1   # xmm1 = [a2, a3]
        vaddpd  %xmm0, %xmm1, %xmm1     # xmm1 = [a2+a0, a3+a1]
        vpermilpd $1, %xmm1, %xmm3      # xmm3 = [a3+a1, a2+a0]
        vaddsd  %xmm1, %xmm3, %xmm3     # xmm3 = sumA = (a0+a2) + (a1+a3)
        vaddpd  %ymm5, %ymm4, %ymm4     # accB0 += accB1
        vextractf128 $1, %ymm4, %xmm2   # xmm2 = [b2, b3]
        vaddpd  %xmm4, %xmm2, %xmm2     # xmm2 = [b2+b0, b3+b1]
        vpermilpd $1, %xmm2, %xmm4      # xmm4 = [b3+b1, b2+b0]
        vaddsd  %xmm2, %xmm4, %xmm4     # xmm4 = sumB
        vmulsd  %xmm8, %xmm3, %xmm3     # xmm3 = alpha * sumA
        vfmadd231sd %xmm4, %xmm9, %xmm3 # xmm3 += beta * sumB
        vmovsd  %xmm3, (%rbp)           # y[i] = result
        add     $8, %rbp
        add     %r10, %rsi              # advance A row pointer
        add     %r10, %rdx              # advance B row pointer
        inc     %rdi
        cmp     %rbx, %rdi
        jb      .Lrow

        vzeroupper
        pop     %rbp
        pop     %rbx
        ret
