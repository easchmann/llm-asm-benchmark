# ---------------------------------------------------------------------------
# gesummv — polybench-style kernel:
#
#     y[i] = alpha * sum_j A[i][j]*x[j]  +  beta * sum_j B[i][j]*x[j]
#
# A and B are n x n row-major matrices (element (i,j) at index i*n + j);
# x and y have n elements.  y is only written, never read.  tmp is unused:
# both dot products are accumulated in registers while each row is streamed
# exactly once.
#
# GNU as, AT&T syntax, System V AMD64.  AVX (256-bit) math with a scalar
# tail; no AVX-512, no FMA (plain mul/add keeps naive-reference rounding),
# no calls, only caller-saved registers touched.
#
# Argument mapping (SysV):
#   %rdi = n            %xmm0 = alpha
#   %rsi = A            %xmm1 = beta
#   %rdx = B
#   %rcx = tmp (unused)
#   %r8  = x
#   %r9  = y
#
# Internal map:
#   %rdi = n (kept whole function)   %r10 = rows remaining
#   %rsi = current A row base        %r11 = n - n%4 (vector width)
#   %rdx = current B row base        %rcx = j index
#   %r8  = x base  %r9 = y cursor
#   %xmm2 = accA   %xmm3 = accB   %xmm4/%xmm5 (+ ymm halves) = scratch
# ---------------------------------------------------------------------------

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function

gesummv:
        movq    %rdi, %r10              # rows remaining = n
        testq   %rdi, %rdi              # (spec: n >= 1; guard anyway)
        je      .Ldone
        movq    %rdi, %r11
        andq    $-4, %r11               # r11 = n - (n mod 4)

.Lrow:                                  # ---- one output row ----
        vxorpd  %xmm2, %xmm2, %xmm2     # accA = 0.0
        vxorpd  %xmm3, %xmm3, %xmm3     # accB = 0.0
        xorl    %ecx, %ecx              # j = 0

.Lvloop:                                # 4 doubles per pass
        vmovupd (%r8,%rcx,8), %ymm4     # x[j..j+3]
        vmovupd (%rsi,%rcx,8), %ymm5    # A[i][j..j+3]
        vmulpd  %ymm4, %ymm5, %ymm5     # A .* x
        vaddpd  %ymm5, %ymm2, %ymm2     # accA += A .* x
        vmovupd (%rdx,%rcx,8), %ymm5    # B[i][j..j+3]
        vmulpd  %ymm4, %ymm5, %ymm5     # B .* x
        vaddpd  %ymm5, %ymm3, %ymm3     # accB += B .* x
        addq    $4, %rcx
        cmpq    %r11, %rcx
        jb      .Lvloop                 # while (j < n - n%4)   (unsigned)

        # --- horizontal reduce accA: [s0 s1 s2 s3] -> scalar ---
        vextractf128 $1, %ymm2, %xmm4    # xmm4 = [s2, s3]
        vaddpd   %xmm4, %xmm2, %xmm2     # lo = s0+s2, hi = s1+s3
        vunpckhpd %xmm2, %xmm2, %xmm4    # xmm4 = [s1+s3, s1+s3]
        vaddsd   %xmm4, %xmm2, %xmm2     # accA = (s0+s2) + (s1+s3)

        # --- horizontal reduce accB likewise ---
        vextractf128 $1, %ymm3, %xmm4
        vaddpd   %xmm4, %xmm3, %xmm3
        vunpckhpd %xmm3, %xmm3, %xmm4
        vaddsd   %xmm4, %xmm3, %xmm3     # accB = total

        movq    %r11, %rcx              # tail: j = n - n%4  (may be 0)
.Ltloop:
        vmovsd  (%r8,%rcx,8), %xmm4     # x[j]
        vmovsd  (%rsi,%rcx,8), %xmm5    # A[i][j]
        vmulsd  %xmm4, %xmm5, %xmm5     # A[i][j] * x[j]
        vaddsd  %xmm5, %xmm2, %xmm2     # accA += ...
        vmovsd  (%rdx,%rcx,8), %xmm5    # B[i][j]
        vmulsd  %xmm4, %xmm5, %xmm5     # B[i][j] * x[j]
        vaddsd  %xmm5, %xmm3, %xmm3     # accB += ...
        incq    %rcx
        cmpq    %rdi, %rcx              # while (j < n)
        jb      .Ltloop

        vmulsd  %xmm0, %xmm2, %xmm2     # alpha * dot(A[i][:], x)
        vmulsd  %xmm1, %xmm3, %xmm3     # beta  * dot(B[i][:], x)
        vaddsd  %xmm3, %xmm2, %xmm2     # y[i] = alpha*A*x + beta*B*x
        vmovsd  %xmm2, (%r9)            # store y[i]

        addq    $8, %r9                 # advance y cursor
        leaq    (%rsi,%rdi,8), %rsi     # A row pointer += n doubles
        leaq    (%rdx,%rdi,8), %rdx     # B row pointer += n doubles
        decq    %r10
        jnz     .Lrow

.Ldone:
        vzeroupper
        ret
.Lend:
        .size   gesummv, .Lend-gesummv

        .section .note.GNU-stack, "", @progbits
