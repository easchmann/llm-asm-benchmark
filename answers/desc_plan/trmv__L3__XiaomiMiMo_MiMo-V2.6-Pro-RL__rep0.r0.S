#
# trmv(n, L, x, y) : y = L * x   with L lower-triangular (row-major, n x n)
#
#   void trmv(long n, const double *L, const double *x, double *y);
#
# SysV AMD64 ABI:  rdi = n, rsi = L, rdx = x, rcx = y
#
# Only caller-saved registers are used, so no prologue/epilogue is needed.
#

        .text
        .globl  trmv
        .type   trmv, @function
        .p2align 4
trmv:
        # --- defensive early exit for n <= 0 (spec says n >= 1) ---
        testq   %rdi, %rdi
        jle     .Ldone

        # --- setup -------------------------------------------------------
        #  r8  = RS = 8*n          (row stride of L in bytes)
        #  rdi = y_end = y + 8*n   (one past the last y element)
        #  r9  = end of row 0 of L (row 0 has exactly one stored element)
        #  rsi = base of the current row of L
        #  r10 = scan pointer into the current row of L
        #  r11 = scan pointer into x (reset to the base of x each row)
        #  rcx = current y element
        #  rax = scratch for end tests
        shlq    $3, %rdi                # rdi = 8*n
        movq    %rdi, %r8               # r8  = 8*n
        leaq    (%rcx,%r8), %rdi        # rdi = y + 8*n (y_end)
        leaq    8(%rsi), %r9            # end of row 0 (exclusive)

        .p2align 4
# ---------------- outer loop: one iteration per row ----------------------
.Lrow:
        cmpq    %rdi, %rcx
        jae     .Ldone                  # all rows done

        movq    %rsi, %r10              # L pointer  = start of this row
        movq    %rdx, %r11              # x pointer  = x[0]

        # k = (r9 - r10)/8 elements in this row; if k < 4 use the scalar path
        leaq    32(%r10), %rax
        cmpq    %r9, %rax
        ja      .Lscalar

        vxorpd  %ymm0, %ymm0, %ymm0     # 4 independent accumulators
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3

        .p2align 4
# ---------------- main vector loop: 16 elements (128 bytes) -------------
.Lmain:
        leaq    128(%r10), %rax
        cmpq    %r9, %rax
        ja      .Lshort                 # not enough room for another block

        vmovupd (%r10), %ymm4
        vmovupd (%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        vmovupd 32(%r10), %ymm4
        vmovupd 32(%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm1, %ymm1

        vmovupd 64(%r10), %ymm4
        vmovupd 64(%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2

        vmovupd 96(%r10), %ymm4
        vmovupd 96(%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3

        addq    $128, %r10
        addq    $128, %r11
        jmp     .Lmain

        .p2align 4
# ---------------- short vector loop: 4 elements (32 bytes) ---------------
.Lshort:
        leaq    32(%r10), %rax
        cmpq    %r9, %rax
        ja      .Lreduce

        vmovupd (%r10), %ymm4
        vmovupd (%r11), %ymm5
        vmulpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0

        addq    $32, %r10
        addq    $32, %r11
        jmp     .Lshort

# ---------------- horizontal reduction of the vector accumulators --------
.Lreduce:
        vaddpd  %ymm1, %ymm0, %ymm0     # ymm0 = acc0+acc1 + acc2+acc3
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vextractf128 $1, %ymm0, %xmm4   # add the two 128-bit halves
        vaddpd  %xmm4, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm4   # add the two remaining lanes
        vaddsd  %xmm4, %xmm0, %xmm0

# ---------------- scalar tail: 0..3 elements ----------------------------
.Ltail:
        cmpq    %r9, %r10
        jae     .Lstore
        vmovsd  (%r10), %xmm4
        vmulsd  (%r11), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    $8, %r10
        addq    $8, %r11
        jmp     .Ltail

# ---------------- pure scalar row (k = 1, 2 or 3) ------------------------
.Lscalar:
        # at least one element is guaranteed, so seed the accumulator with
        # the first product (preserves e.g. the sign of a zero result).
        vmovsd  (%r10), %xmm0
        vmulsd  (%r11), %xmm0, %xmm0
        addq    $8, %r10
        addq    $8, %r11
.Lscalar_loop:
        cmpq    %r9, %r10
        jae     .Lstore
        vmovsd  (%r10), %xmm4
        vmulsd  (%r11), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    $8, %r10
        addq    $8, %r11
        jmp     .Lscalar_loop

# ---------------- store the row result and advance the pointers ----------
.Lstore:
        vmovsd  %xmm0, (%rcx)

        addq    $8, %rcx                # next y element
        addq    %r8, %rsi               # next row start = row start + 8*n
        leaq    8(%r9,%r8), %r9         # next row end   = row end + 8*n + 8
        jmp     .Lrow

# ---------------- done ---------------------------------------------------
.Ldone:
        vzeroupper
        ret
        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
