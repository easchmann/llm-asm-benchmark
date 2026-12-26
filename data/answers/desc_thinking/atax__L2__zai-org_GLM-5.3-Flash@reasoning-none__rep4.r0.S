# =============================================================================
# atax.S — y = A^T · (A · x)
#
#   void atax(long m, long n, const double *A, const double *x,
#             double *y, double *tmp)
#
#   A  : m x n double matrix, row-major, element (i,j) at A[i*n + j]
#   x  : length n (input)
#   y  : length n (output; initial contents undefined)
#   tmp: length m (scratch, holds the intermediate vector A*x)
#
# Algorithm:
#   Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]      (dot product of row i with x)
#   Phase 2: y      = sum_i tmp[i] * A[i,:]     (y zeroed, then one scaled row
#                                                sweep per row i of A)
#
# GNU assembler, AT&T syntax, x86-64 System V ABI (Linux):
#   rdi = m   rsi = n   rdx = A   rcx = x   r8 = y   r9 = tmp
#
# Vectorization: AVX (VEX) 256-bit main paths, 128-bit and scalar tails,
# two 4-lane accumulators, VEX horizontal reductions.
# No AVX-512, no external calls, runtime m/n.
# =============================================================================

        .text
        .globl  atax
        .type   atax, @function
        .p2align 4
atax:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # ---- map arguments to callee-saved registers ----
        movq    %rdi, %rbx              # rbx = m
        movq    %rsi, %rbp              # rbp = n
        movq    %rdx, %r12              # r12 = A
        movq    %rcx, %r13              # r13 = x
        movq    %r8,  %r14              # r14 = y
        movq    %r9,  %r15              # r15 = tmp running pointer
        movq    %r9,  %r10              # r10 = tmp base (needed in phase 2)

# ---------------------------------------------------------------------------
# y[0 .. n-1] = 0.0
# ---------------------------------------------------------------------------
        movq    %r14, %rax
        movq    %rbp, %rcx
        vxorps  %ymm0, %ymm0, %ymm0
.Lzero_y:
        cmpq    $4, %rcx
        jb      .Lzero_2
        vmovups %ymm0, (%rax)
        addq    $32, %rax
        subq    $4, %rcx
        jmp     .Lzero_y
.Lzero_2:
        cmpq    $2, %rcx
        jb      .Lzero_1
        vmovups %xmm0, (%rax)
        addq    $16, %rax
        subq    $2, %rcx
.Lzero_1:
        testq   %rcx, %rcx
        jz      .Lzero_done
        vmovsd  %xmm0, (%rax)
.Lzero_done:

# ---------------------------------------------------------------------------
# Phase 1:  tmp[i] = dot(A row i, x)
#   r11 walks A linearly over all rows, r8 walks x (reset per row),
#   r15 walks tmp (one store per row).
# ---------------------------------------------------------------------------
        movq    %r12, %r11
        movq    %rbx, %rcx              # row counter (m)
.Lrow1:
        vxorps  %ymm0, %ymm0, %ymm0     # accumulator 0
        vxorps  %ymm3, %ymm3, %ymm3     # accumulator 1
        movq    %r13, %r8
        movq    %rbp, %r9               # elements left in this row
.Ldot8:                                 # 8 doubles per iteration
        cmpq    $8, %r9
        jb      .Ldot4
        vmovupd (%r11), %ymm1
        vmovupd (%r8),  %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 32(%r11), %ymm1
        vmovupd 32(%r8),  %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm3
        addq    $64, %r11
        addq    $64, %r8
        subq    $8, %r9
        jmp     .Ldot8
.Ldot4:                                 # one 4-double block
        cmpq    $4, %r9
        jb      .Ldotred
        vmovupd (%r11), %ymm1
        vmovupd (%r8),  %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $32, %r11
        addq    $32, %r8
        subq    $4, %r9
.Ldotred:                               # horizontal reduce of both accumulators
        vaddpd  %ymm3, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2     # xmm2 lane 0 = sum so far
.Ldot2:                                 # one remaining pair (if any)
        cmpq    $2, %r9
        jb      .Ldotsc
        vmovupd (%r11), %xmm1
        vmovupd (%r8),  %xmm3
        vmulpd  %xmm3, %xmm1, %xmm1
        vhaddpd %xmm1, %xmm1, %xmm1     # lane 0 = pair sum
        vaddsd  %xmm1, %xmm2, %xmm2
        addq    $16, %r11
        addq    $16, %r8
        subq    $2, %r9
.Ldotsc:                                # scalar tail (0 or 1 element)
        testq   %r9, %r9
        jz      .Ldotstore
        vmovsd  (%r8),  %xmm1
        vmulsd  (%r11), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm2, %xmm2
        addq    $8, %r11
        addq    $8, %r8
        decq    %r9
        jnz     .Ldotsc
.Ldotstore:
        vmovsd  %xmm2, (%r15)
        addq    $8, %r15
        decq    %rcx
        jnz     .Lrow1

# ---------------------------------------------------------------------------
# Phase 2:  y = sum_i tmp[i] * A[i,:]
#   r11 walks A, r8 walks y (reset per row), r15 walks tmp,
#   ymm2 holds tmp[i] broadcast to all lanes.  y was zeroed above.
# ---------------------------------------------------------------------------
        movq    %r10, %r15              # reset tmp pointer to tmp[0]
        movq    %r12, %r11
        movq    %rbx, %rcx              # row counter (m)
.Lrow2:
        vbroadcastsd (%r15), %ymm2
        movq    %r14, %r8
        movq    %rbp, %r9               # elements left in this row
.Lupd8:                                 # 8 doubles per iteration
        cmpq    $8, %r9
        jb      .Lupd4
        vmovupd (%r11), %ymm1
        vmulpd  %ymm2, %ymm1, %ymm1
        vmovupd (%r8),  %ymm3
        vaddpd  %ymm1, %ymm3, %ymm3
        vmovupd %ymm3, (%r8)
        vmovupd 32(%r11), %ymm1
        vmulpd  %ymm2, %ymm1, %ymm1
        vmovupd 32(%r8),  %ymm3
        vaddpd  %ymm1, %ymm3, %ymm3
        vmovupd %ymm3, 32(%r8)
        addq    $64, %r11
        addq    $64, %r8
        subq    $8, %r9
        jmp     .Lupd8
.Lupd4:                                 # one 4-double block
        cmpq    $4, %r9
        jb      .Lupd2
        vmovupd (%r11), %ymm1
        vmulpd  %ymm2, %ymm1, %ymm1
        vmovupd (%r8),  %ymm3
        vaddpd  %ymm1, %ymm3, %ymm3
        vmovupd %ymm3, (%r8)
        addq    $32, %r11
        addq    $32, %r8
        subq    $4, %r9
.Lupd2:                                 # one remaining pair (if any)
        cmpq    $2, %r9
        jb      .Lupdsc
        vmovupd (%r11), %xmm1
        vmulpd  %xmm2, %xmm1, %xmm1
        vmovupd (%r8),  %xmm3
        vaddpd  %xmm1, %xmm3, %xmm3
        vmovupd %xmm3, (%r8)
        addq    $16, %r11
        addq    $16, %r8
        subq    $2, %r9
.Lupdsc:                                # scalar tail (0 or 1 element)
        testq   %r9, %r9
        jz      .Lupdnext
.Lupdsc1:
        vmovsd  (%r11), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1
        vmovsd  (%r8),  %xmm3
        vaddsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, (%r8)
        addq    $8, %r11
        addq    $8, %r8
        decq    %r9
        jnz     .Lupdsc1
.Lupdnext:
        addq    $8, %r15
        decq    %rcx
        jnz     .Lrow2

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
