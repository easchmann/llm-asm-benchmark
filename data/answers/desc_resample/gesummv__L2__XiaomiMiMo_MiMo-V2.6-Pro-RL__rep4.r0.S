# ---------------------------------------------------------------------------
#  gesummv
#
#  void gesummv(long n, double alpha, double beta,
#               const double *A, const double *B,
#               double *tmp, const double *x, double *y)
#
#  Computes   y = alpha * A * x + beta * B * x
#  with A, B stored row-major (n x n), x,y,tmp of length n.
#  tmp[i] receives the intermediate value (A*x)[i]; its contents are not
#  relied upon afterwards.
#
#  System V AMD64 ABI:
#      rdi  = n,  xmm0 = alpha*,  xmm1 = beta
#      rsi  = A,  rdx = B,  rcx = tmp,  r8 = x,  r9 = y
#
#  AVX/AVX2 only (no AVX-512), no calls, no stack frame.
# ---------------------------------------------------------------------------

        .text
        .p2align 4
        .globl  gesummv
        .type   gesummv, @function
gesummv:

        # ---- operand set up ------------------------------------------------
        vmovapd %xmm0, %xmm14           # xmm14 = alpha
        vmovapd %xmm1, %xmm15           # xmm15 = beta

        mov     %rdi, %rax              # rax = n
        mov     %rsi, %rdi              # rdi = A   (running cursor)
        mov     %rdx, %rsi              # rsi = B   (running cursor)
        mov     %rcx, %rdx              # rdx = tmp (running cursor)
        mov     %r9,  %rcx              # rcx = y   (running cursor)
        shl     $3,   %rax              # rax = n*8   (row stride in bytes)
        mov     %rax, %r10              # r10 = row stride
        add     %rax, %r9               # r9  = y + n   (one past the end)
        #  r8  = x (fixed), r11 = byte offset inside the current row,
        #  rax = bytes still to do inside the current row

        .p2align 4
.Lrow:
        cmp     %r9, %rcx
        jae     .Ldone                  # all rows processed

        # zero the accumulators:
        #   ymm0..ymm3 -> partial sums of the row of A (4 lanes each)
        #   ymm4..ymm7 -> partial sums of the row of B (4 lanes each)
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        vpxor   %ymm2, %ymm2, %ymm2
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %ymm4, %ymm4, %ymm4
        vpxor   %ymm5, %ymm5, %ymm5
        vpxor   %ymm6, %ymm6, %ymm6
        vpxor   %ymm7, %ymm7, %ymm7

        xor     %r11, %r11              # byte offset j = 0
        mov     %r10, %rax              # bytes left in this row

        # ---------------- 16 elements at a time ---------------------------
        .p2align 4
.L16:
        cmp     $128, %rax
        jb      .L8

        vmovupd 0(%r8,%r11),  %ymm8     # x[j .. j+3]
        vmovupd 32(%r8,%r11), %ymm9     # x[j+4 .. j+7]
        vmovupd 64(%r8,%r11), %ymm10    # x[j+8 .. j+11]
        vmovupd 96(%r8,%r11), %ymm11    # x[j+12 .. j+15]

        # row of A:  tmp[i] partials
        vmulpd  0(%rdi,%r11),  %ymm8,  %ymm12
        vaddpd  %ymm12, %ymm0, %ymm0
        vmulpd  32(%rdi,%r11), %ymm9,  %ymm12
        vaddpd  %ymm12, %ymm1, %ymm1
        vmulpd  64(%rdi,%r11), %ymm10, %ymm12
        vaddpd  %ymm12, %ymm2, %ymm2
        vmulpd  96(%rdi,%r11), %ymm11, %ymm12
        vaddpd  %ymm12, %ymm3, %ymm3

        # row of B:  y[i] partials
        vmulpd  0(%rsi,%r11),  %ymm8,  %ymm12
        vaddpd  %ymm12, %ymm4, %ymm4
        vmulpd  32(%rsi,%r11), %ymm9,  %ymm12
        vaddpd  %ymm12, %ymm5, %ymm5
        vmulpd  64(%rsi,%r11), %ymm10, %ymm12
        vaddpd  %ymm12, %ymm6, %ymm6
        vmulpd  96(%rsi,%r11), %ymm11, %ymm12
        vaddpd  %ymm12, %ymm7, %ymm7

        add     $128, %r11
        sub     $128, %rax
        jmp     .L16

        # ---------------- 8 elements -------------------------------------
.L8:
        cmp     $64, %rax
        jb      .Ltail_set

        vmovupd 0(%r8,%r11),  %ymm8
        vmovupd 32(%r8,%r11), %ymm9

        vmulpd  0(%rdi,%r11),  %ymm8, %ymm12
        vaddpd  %ymm12, %ymm0, %ymm0
        vmulpd  32(%rdi,%r11), %ymm9, %ymm12
        vaddpd  %ymm12, %ymm1, %ymm1

        vmulpd  0(%rsi,%r11),  %ymm8, %ymm12
        vaddpd  %ymm12, %ymm4, %ymm4
        vmulpd  32(%rsi,%r11), %ymm9, %ymm12
        vaddpd  %ymm12, %ymm5, %ymm5

        add     $64, %r11
        sub     $64, %rax

        # ---------------- 4 elements -------------------------------------
.L4:
        cmp     $32, %rax
        jb      .Ltail_set

        vmovupd 0(%r8,%r11), %ymm8

        vmulpd  0(%rdi,%r11), %ymm8, %ymm12
        vaddpd  %ymm12, %ymm0, %ymm0
        vmulpd  0(%rsi,%r11), %ymm8, %ymm12
        vaddpd  %ymm12, %ymm4, %ymm4

        add     $32, %r11
        sub     $32, %rax

        # ---------------- scalar tail (1..3 elements) --------------------
.Ltail_set:
        vpxor   %xmm12, %xmm12, %xmm12  # scalar tail accumulator for A
        vpxor   %xmm13, %xmm13, %xmm13  # scalar tail accumulator for B
        .p2align 4
.Ltail:
        cmp     $8, %rax
        jb      .Lreduce

        vmovsd  0(%r8,%r11),  %xmm8     # x[j]
        vmovsd  0(%rdi,%r11), %xmm9     # A[i][j]
        vmulsd  %xmm8, %xmm9, %xmm9
        vaddsd  %xmm9, %xmm12, %xmm12
        vmovsd  0(%rsi,%r11), %xmm9     # B[i][j]
        vmulsd  %xmm8, %xmm9, %xmm9
        vaddsd  %xmm9, %xmm13, %xmm13

        add     $8,  %r11
        sub     $8,  %rax
        jmp     .Ltail

        # ---------------- horizontal reduction of the row ----------------
.Lreduce:
        # A part  -> scalar sA in xmm0[0]
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm8
        vaddpd  %xmm8, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm8
        vaddsd  %xmm8, %xmm0, %xmm0
        vaddsd  %xmm12, %xmm0, %xmm0    # add the scalar tail

        # B part  -> scalar sB in xmm4[0]
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        vextractf128 $1, %ymm4, %xmm8
        vaddpd  %xmm8, %xmm4, %xmm4
        vpermilpd $1, %xmm4, %xmm8
        vaddsd  %xmm8, %xmm4, %xmm4
        vaddsd  %xmm13, %xmm4, %xmm4    # add the scalar tail

        # ---------------- y[i] = alpha*sA + beta*sB, tmp[i] = sA --------
        vmovsd  %xmm0, (%rdx)           # tmp[i]
        vmulsd  %xmm14, %xmm0, %xmm2    # alpha * sA
        vmulsd  %xmm15, %xmm4, %xmm3    # beta  * sB
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%rcx)           # y[i]

        # ---------------- next row ---------------------------------------
        add     %r10, %rdi              # A   += n
        add     %r10, %rsi              # B   += n
        add     $8,   %rdx              # tmp += 1
        add     $8,   %rcx              # y   += 1
        jmp     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
