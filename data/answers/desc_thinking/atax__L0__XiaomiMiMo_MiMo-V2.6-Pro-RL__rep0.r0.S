# ---------------------------------------------------------------------------
# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp);
#
# System V AMD64 arguments:  %rdi=m  %rsi=n  %rdx=A  %rcx=x  %r8=y  %r9=tmp
#
# A is row-major m x n, element (i,j) is A[i*n + j].
#
#   for j:  y[j]   = 0
#   for i:  tmp[i] = sum_j A[i*n+j] * x[j]
#           for j: y[j] += A[i*n+j] * tmp[i]
#
# Register allocation
#   %rdi  current row pointer (A + i*n)      %r12  n
#   %r13  m                                  %r11  8*n (row stride, bytes)
#   %r14  x base                             %r15  y base
#   %rbx  tmp base (also holds tmp[i])       %r10  rows remaining
#   %rsi,%rdx,%rax,%rcx  scratch ptr / counter in inner loops
#   %ymm0..%ymm3 dot accumulators  (ymm3 becomes broadcast of tmp[i])
#   %ymm4..%ymm7 scratch vectors
#   %xmm8 accumulator for the scalar tail of the dot product
#
# Only AVX/AVX2 instructions are used (no FMA, no AVX-512), no calls are made.
# Unaligned loads/stores are used so no assumption on alignment is needed.
# Callee-saved registers are preserved, and vzeroupper is issued before
# returning to avoid AVX/SSE transition penalties in the caller.
# ---------------------------------------------------------------------------

        .text
        .p2align 4
        .globl  atax
        .type   atax, @function
atax:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r13              # r13 = m
        movq    %rsi, %r12              # r12 = n
        movq    %rcx, %r14              # r14 = x
        movq    %r8,  %r15              # r15 = y
        movq    %r9,  %rbx              # rbx = tmp
        movq    %rdx, %rdi              # rdi = A (current row)
        movq    %r12, %r11
        shll    $3,   %r11d             # r11 = 8*n  (bytes per row)

        # ------------------ y[0 .. n) = 0.0 ---------------------
        vpxor   %ymm0, %ymm0, %ymm0
        movq    %r15, %rsi              # p = y
        movq    %r12, %rax              # remaining = n
        cmpq    $4,   %rax
        jb      .Lzero_tail
        .p2align 4
.Lzero_vec:
        vmovupd %ymm0, (%rsi)
        addq    $32,  %rsi
        subq    $4,   %rax
        cmpq    $4,   %rax
        jae     .Lzero_vec
.Lzero_tail:
        testq   %rax, %rax
        jz      .Lzero_done
.Lzero_scalar:
        movq    $0,   (%rsi)
        addq    $8,   %rsi
        decq    %rax
        jnz     .Lzero_scalar
.Lzero_done:

        movq    %r13, %r10              # rows remaining = m

        # ================== main loop over rows ==================
        .p2align 4
.Lrow:
        # ---------- tmp[i] = sum_j A[i*n+j] * x[j] --------------
        movq    %rdi, %rsi              # pa  = current row
        movq    %r14, %rdx              # px  = x
        movq    %r12, %rax              # cnt = n

        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3
        vxorpd  %xmm8, %xmm8, %xmm8

        cmpq    $16,  %rax
        jb      .Ldot4_chk
        .p2align 4
.Ldot16:                                # 16 doubles per iteration
        vmovupd (%rsi),      %ymm4
        vmovupd 32(%rsi),    %ymm5
        vmovupd 64(%rsi),    %ymm6
        vmovupd 96(%rsi),    %ymm7
        vmulpd  (%rdx),      %ymm4, %ymm4
        vmulpd  32(%rdx),    %ymm5, %ymm5
        vmulpd  64(%rdx),    %ymm6, %ymm6
        vmulpd  96(%rdx),    %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        addq    $128, %rsi
        addq    $128, %rdx
        subq    $16,  %rax
        cmpq    $16,  %rax
        jae     .Ldot16

.Ldot4_chk:
        cmpq    $4,   %rax
        jb      .Ldot_scal
        .p2align 4
.Ldot4:                                 # 4 doubles per iteration
        vmovupd (%rsi), %ymm4
        vmovupd (%rdx), %ymm5
        vmulpd  %ymm5,  %ymm4, %ymm4
        vaddpd  %ymm4,  %ymm0, %ymm0
        addq    $32,    %rsi
        addq    $32,    %rdx
        subq    $4,     %rax
        cmpq    $4,     %rax
        jae     .Ldot4

.Ldot_scal:
        testq   %rax, %rax
        jz      .Ldot_red
.Ldot_s_loop:
        vmovsd  (%rsi), %xmm4
        vmovsd  (%rdx), %xmm5
        vmulsd  %xmm5,  %xmm4, %xmm4
        vaddsd  %xmm4,  %xmm8, %xmm8
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rax
        jnz     .Ldot_s_loop

.Ldot_red:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0     # ymm0 = 4 partial sums
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     # [p0+p2, p1+p3]
        vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1[0] = xmm0[1]
        vaddsd  %xmm1, %xmm0, %xmm0     # scalar sum of 4 lanes
        vaddsd  %xmm8, %xmm0, %xmm0     # plus scalar tail
        vmovsd  %xmm0, (%rbx)           # tmp[i] = ...
        vbroadcastsd (%rbx), %ymm3      # t = 4 copies of tmp[i]

        # ---------- y[j] += A[i*n+j] * tmp[i] -------------------
        movq    %rdi, %rsi              # pa = current row
        movq    %r15, %rcx              # py = y
        movq    %r12, %rax              # cnt = n

        cmpq    $16,  %rax
        jb      .Lupd4_chk
        .p2align 4
.Lupd16:                                # 16 doubles per iteration
        vmovupd (%rsi),      %ymm4
        vmovupd 32(%rsi),    %ymm5
        vmovupd 64(%rsi),    %ymm6
        vmovupd 96(%rsi),    %ymm7
        vmulpd  %ymm3, %ymm4, %ymm4
        vmulpd  %ymm3, %ymm5, %ymm5
        vmulpd  %ymm3, %ymm6, %ymm6
        vmulpd  %ymm3, %ymm7, %ymm7
        vaddpd  (%rcx),      %ymm4, %ymm4
        vaddpd  32(%rcx),    %ymm5, %ymm5
        vaddpd  64(%rcx),    %ymm6, %ymm6
        vaddpd  96(%rcx),    %ymm7, %ymm7
        vmovupd %ymm4, (%rcx)
        vmovupd %ymm5, 32(%rcx)
        vmovupd %ymm6, 64(%rcx)
        vmovupd %ymm7, 96(%rcx)
        addq    $128, %rsi
        addq    $128, %rcx
        subq    $16,  %rax
        cmpq    $16,  %rax
        jae     .Lupd16

.Lupd4_chk:
        cmpq    $4,   %rax
        jb      .Lupd_scal
        .p2align 4
.Lupd4:                                 # 4 doubles per iteration
        vmovupd (%rsi), %ymm4
        vmulpd  %ymm3,  %ymm4, %ymm4
        vaddpd  (%rcx), %ymm4, %ymm4
        vmovupd %ymm4,  (%rcx)
        addq    $32,    %rsi
        addq    $32,    %rcx
        subq    $4,     %rax
        cmpq    $4,     %rax
        jae     .Lupd4

.Lupd_scal:
        testq   %rax, %rax
        jz      .Lrow_next
.Lupd_s_loop:
        vmovsd  (%rsi), %xmm4
        vmulsd  (%rbx), %xmm4, %xmm4    # * tmp[i]
        vaddsd  (%rcx), %xmm4, %xmm4    # + y[j]
        vmovsd  %xmm4,  (%rcx)
        addq    $8, %rsi
        addq    $8, %rcx
        decq    %rax
        jnz     .Lupd_s_loop

.Lrow_next:
        addq    %r11, %rdi              # advance to next row
        decq    %r10
        jnz     .Lrow

        # ------------------------- done -------------------------
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   atax, .-atax
