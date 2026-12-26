# =====================================================================
#  void bicg(long m, long n, const double *A, double *s, double *q,
#            const double *p, const double *r)
#
#  BiCG kernel, A is n x m and stored row-major (A[i][j] = A[i*m + j]):
#      q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]     (i = 0..n-1)
#      s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]     (j = 0..m-1)
#
#  GNU assembler, AT&T syntax, x86-64 Linux, System V ABI:
#      rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
#
#  Strategy: one pass over A, row by row.
#    - per row i: s += r[i]*A_row  (vector axpy on s)
#    - per row i: q[i] = dot(A_row, p)  (accumulated in vector lanes)
#  Only SSE2/AVX (256-bit) instructions are used (no FMA, no AVX-512).
# =====================================================================

        .text
        .globl  bicg
        .type   bicg, @function
        .p2align 4
bicg:
        endbr64
        movq    8(%rsp), %r10           # r10 -> r[]

        # ---------------- zero s[0 .. m-1] ----------------
        vxorpd  %ymm6, %ymm6, %ymm6     # ymm6 = 0.0
        movq    %rcx, %r11              # r11 -> s (scratch pointer)
        movq    %rdi, %rax              # rax = m
.Lzs4:  cmpq    $4, %rax
        jb      .Lzs1
        vmovupd %ymm6, (%r11)
        addq    $32, %r11
        subq    $4, %rax
        jmp     .Lzs4
.Lzs1:  testq   %rax, %rax
        je      .Lzs_done
.Lzs1l: vmovsd  %xmm6, (%r11)
        addq    $8, %r11
        decq    %rax
        jne     .Lzs1l
.Lzs_done:

        # ---------------- main loop over rows (i) ----------------
.Lrow:  vbroadcastsd (%r10), %ymm4      # ymm4 = r[i] in all lanes
        vxorpd  %ymm5, %ymm5, %ymm5     # q accumulator #1 (vector)
        vxorpd  %ymm8, %ymm8, %ymm8     # q accumulator #2 (vector)
        vxorpd  %xmm7, %xmm7, %xmm7     # q accumulator for scalar tail
        xorl    %r11d, %r11d            # j = 0
        movq    %rdi, %rax              # rax = elements left = m

        # ---- 8 doubles per iteration (two 4-lane chunks) ----
.Lc8:   cmpq    $8, %rax
        jb      .Lc4
        vmovupd (%rdx,%r11,8), %ymm0    # A[i][j .. j+3]
        vmovupd (%r9,%r11,8), %ymm1     # p[j .. j+3]
        vmovupd 32(%rdx,%r11,8), %ymm10 # A[i][j+4 .. j+7]
        vmovupd 32(%r9,%r11,8), %ymm11  # p[j+4 .. j+7]
        vmulpd  %ymm0, %ymm1, %ymm2     # A*p
        vaddpd  %ymm2, %ymm5, %ymm5     # acc1 += A*p
        vmulpd  %ymm10, %ymm11, %ymm12  # A*p
        vaddpd  %ymm12, %ymm8, %ymm8    # acc2 += A*p
        vmulpd  %ymm0, %ymm4, %ymm3     # r[i]*A
        vmulpd  %ymm10, %ymm4, %ymm13   # r[i]*A
        vmovupd (%rcx,%r11,8), %ymm2    # s[j .. j+3]
        vaddpd  %ymm2, %ymm3, %ymm3     # r[i]*A + s
        vmovupd %ymm3, (%rcx,%r11,8)
        vmovupd 32(%rcx,%r11,8), %ymm2  # s[j+4 .. j+7]
        vaddpd  %ymm2, %ymm13, %ymm13
        vmovupd %ymm13, 32(%rcx,%r11,8)
        addq    $8, %r11
        subq    $8, %rax
        jmp     .Lc8

        # ---- 4 doubles per iteration ----
.Lc4:   cmpq    $4, %rax
        jb      .Ltail
        vmovupd (%rdx,%r11,8), %ymm0    # A[i][j .. j+3]
        vmovupd (%r9,%r11,8), %ymm1     # p[j .. j+3]
        vmulpd  %ymm0, %ymm1, %ymm2     # A*p
        vaddpd  %ymm2, %ymm5, %ymm5     # acc1 += A*p
        vmulpd  %ymm0, %ymm4, %ymm3     # r[i]*A
        vmovupd (%rcx,%r11,8), %ymm2    # s[j .. j+3]
        vaddpd  %ymm2, %ymm3, %ymm3     # r[i]*A + s
        vmovupd %ymm3, (%rcx,%r11,8)
        addq    $4, %r11
        subq    $4, %rax
        jmp     .Lc4

        # ---- scalar tail (0..3 elements) ----
.Ltail: testq   %rax, %rax
        je      .Lrdone
.Ltail_l:
        vmovsd  (%rdx,%r11,8), %xmm0    # a = A[i][j]
        vmulsd  (%r9,%r11,8), %xmm0, %xmm1  # a * p[j]
        vaddsd  %xmm1, %xmm7, %xmm7     # q += a*p[j]
        vmulsd  %xmm4, %xmm0, %xmm1     # a * r[i]
        vaddsd  (%rcx,%r11,8), %xmm1, %xmm1 # a*r[i] + s[j]
        vmovsd  %xmm1, (%rcx,%r11,8)    # s[j] = ...
        incq    %r11
        decq    %rax
        jne     .Ltail_l
.Lrdone:
        # q[i] = horizontal sum of accumulators
        vaddpd  %ymm8, %ymm5, %ymm5     # combine vector accumulators
        vextractf128 $1, %ymm5, %xmm0   # high half
        vaddpd  %xmm0, %xmm5, %xmm0     # pair lanes 0+2, 1+3
        vhaddpd %xmm0, %xmm0, %xmm0     # total in lane 0
        vaddsd  %xmm7, %xmm0, %xmm0     # add scalar tail sum
        vmovsd  %xmm0, (%r8)            # q[i] = ...

        # ---------------- advance pointers, next row ----------------
        movq    %rdi, %rax
        shlq    $3, %rax                # 8*m
        addq    %rax, %rdx              # A -> base of next row
        addq    $8, %r10                # r -> next element
        addq    $8, %r8                 # q -> next element
        decq    %rsi                    # rows left--
        jne     .Lrow

        vzeroupper
        ret

        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
