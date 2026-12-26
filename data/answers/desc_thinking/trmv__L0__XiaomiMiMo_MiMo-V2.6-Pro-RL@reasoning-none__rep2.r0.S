#
# trmv.S
#
# void trmv(long n, const double *L, const double *x, double *y);
#
# System V AMD64 ABI:  n in %rdi, L in %rsi, x in %rdx, y in %rcx
#
# L is n x n row-major, only the lower triangle (j <= i) is referenced.
# For each row i we compute
#     y[i] = sum_{j=0..i} L[i*n + j] * x[j]
# with the native language order:  term j is multiplied and added to a running
# accumulator, and the tail of each row is accumulated in strict scalar order.
#
# Vectorisation: the row products are formed with 256-bit AVX loads + vmulpd
# (no FMA is used, so only SSE2/AVX/AVX2-class instructions appear), and are
# reduced with 4 partial accumulators.  The scalar remainder (0..3 elements)
# is finished in strict order.
#
# Registers used (all caller-saved - no stack, no calls):
#   %rax : rows left
#   %r8  : row stride in bytes (8*n)
#   %r9  : pointer to start of current L row
#   %rdi : x base pointer
#   %rdx : pointer to current y element
#   %rcx : number of elements in the current row (= i+1)
#   %rsi : L scan pointer within the row
#   %r10 : x scan pointer within the row
#   %r11 : elements remaining in the row
#

        .text
        .globl  trmv
        .type   trmv, @function

trmv:
        movq    %rdi, %rax              # rows left
        testq   %rax, %rax
        jle     .Ldone

        movq    %rax, %r8
        shlq    $3, %r8                 # r8 = 8*n  (row stride, bytes)

        movq    %rsi, %r9               # r9 = L row pointer
        movq    %rdx, %rdi              # rdi = x base
        movq    %rcx, %rdx              # rdx = y pointer
        movl    $1, %ecx                # rcx = length of current row (i+1)

# ---------------- row loop ----------------
.Lrow:
        movq    %r9, %rsi               # scan pointer into L row
        movq    %rdi, %r10              # scan pointer into x

        vpxor   %ymm0, %ymm0, %ymm0     # 4 partial accumulators
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %xmm10, %xmm10, %xmm10  # scalar accumulator

        movq    %rcx, %r11              # elements left in this row

# ---- 16 elements per iteration (4 accumulators, 2 loads pairs each 8) ----
.L16:
        cmpq    $16, %r11
        jb      .L8

        vmovupd (%rsi), %ymm4
        vmovupd 32(%rsi), %ymm5
        vmovupd (%r10), %ymm8
        vmovupd 32(%r10), %ymm9
        vmulpd  %ymm8, %ymm4, %ymm4
        vmulpd  %ymm9, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1

        vmovupd 64(%rsi), %ymm4
        vmovupd 96(%rsi), %ymm5
        vmovupd 64(%r10), %ymm8
        vmovupd 96(%r10), %ymm9
        vmulpd  %ymm8, %ymm4, %ymm4
        vmulpd  %ymm9, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm5, %ymm3, %ymm3

        addq    $128, %rsi
        addq    $128, %r10
        subq    $16, %r11
        jmp     .L16

# ---- 8 elements ----
.L8:
        cmpq    $8, %r11
        jb      .L4

        vmovupd (%rsi), %ymm4
        vmovupd 32(%rsi), %ymm5
        vmovupd (%r10), %ymm8
        vmovupd 32(%r10), %ymm9
        vmulpd  %ymm8, %ymm4, %ymm4
        vmulpd  %ymm9, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1

        addq    $64, %rsi
        addq    $64, %r10
        subq    $8, %r11

# ---- 4 elements ----
.L4:
        cmpq    $4, %r11
        jb      .Ls

        vmovupd (%rsi), %ymm4
        vmovupd (%r10), %ymm8
        vmulpd  %ymm8, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        addq    $32, %rsi
        addq    $32, %r10
        subq    $4, %r11

# ---- scalar tail (0..3 elements), strict order ----
.Ls:
        testq   %r11, %r11
        jz      .Lred

        vmovsd  (%rsi), %xmm4
        vmovsd  (%r10), %xmm8
        vmulsd  %xmm8, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm10, %xmm10

        addq    $8, %rsi
        addq    $8, %r10
        decq    %r11
        jmp     .Ls

# ---- final reduction of the vector accumulators ----
.Lred:
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm4
        vhaddpd %xmm4, %xmm4, %xmm4         # xmm4[0] = sum of acc 0

        vextractf128 $1, %ymm1, %xmm5
        vaddpd  %xmm5, %xmm1, %xmm5
        vhaddpd %xmm5, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4

        vextractf128 $1, %ymm2, %xmm5
        vaddpd  %xmm5, %xmm2, %xmm5
        vhaddpd %xmm5, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4

        vextractf128 $1, %ymm3, %xmm5
        vaddpd  %xmm5, %xmm3, %xmm5
        vhaddpd %xmm5, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4

        vaddsd  %xmm10, %xmm4, %xmm4        # scalar tail last
        vmovsd  %xmm4, (%rdx)

        addq    %r8, %r9                    # next L row
        addq    $8, %rdx                    # next y element
        incq    %rcx                        # row length grows by one
        decq    %rax                        # one row finished
        jnz     .Lrow

        vzeroupper

.Ldone:
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
