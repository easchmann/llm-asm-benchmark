        .text
        .globl  atax
        .type   atax, @function
atax:
        # System V args:
        #   rdi = m, rsi = n, rdx = A (row pointer), rcx = x, r8 = y, r9 = tmp
        mov     %rsi, %r11
        and     $-4, %r11               # r11 = n rounded down to a multiple of 4

        # ---------------------------------------------------------------
        # y = 0
        # ---------------------------------------------------------------
        xor     %r10d, %r10d            # j = 0
        vxorpd  %ymm0, %ymm0, %ymm0
        cmp     %r11, %r10
        jae     .Lclr_sc

        .p2align 4
.Lclr_vec:
        vmovupd %ymm0, (%r8,%r10,8)     # y[j..j+3] = 0
        add     $4, %r10
        cmp     %r11, %r10
        jb      .Lclr_vec

.Lclr_sc:
        cmp     %rsi, %r10
        jae     .Lrow

        .p2align 4
.Lclr_sc_loop:
        movq    $0, (%r8,%r10,8)        # y[j] = 0
        inc     %r10
        cmp     %rsi, %r10
        jb      .Lclr_sc_loop

        # ---------------------------------------------------------------
        # row loop:  rdi = remaining rows, rdx -> A[i][0], r9 -> tmp[i]
        # ---------------------------------------------------------------
        .p2align 4
.Lrow:
        # ---- tmp[i] = sum_j A[i][j] * x[j] ----
        vxorpd  %ymm0, %ymm0, %ymm0     # 4-lane accumulator
        xor     %r10d, %r10d            # j = 0
        cmp     %r11, %r10
        jae     .Ldot_red

        .p2align 4
.Ldot_vec:
        vmovupd (%rdx,%r10,8), %ymm1    # A[i][j..j+3]
        vmulpd  (%rcx,%r10,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        add     $4, %r10
        cmp     %r11, %r10
        jb      .Ldot_vec

.Ldot_red:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     # full scalar sum in xmm0[0]

        cmp     %rsi, %r10
        jae     .Ldot_done

        .p2align 4
.Ldot_sc:
        vmovsd  (%rdx,%r10,8), %xmm1
        vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        inc     %r10
        cmp     %rsi, %r10
        jb      .Ldot_sc

.Ldot_done:
        vmovsd  %xmm0, (%r9)            # tmp[i] = s
        vbroadcastsd (%r9), %ymm2       # s in all four lanes

        # ---- y[j] += A[i][j] * tmp[i]  for all j ----
        xor     %r10d, %r10d
        cmp     %r11, %r10
        jae     .Lupd_sc

        .p2align 4
.Lupd_vec:
        vmovupd (%rdx,%r10,8), %ymm1    # A[i][j..j+3]
        vmulpd  %ymm2, %ymm1, %ymm1     # * s
        vaddpd  (%r8,%r10,8), %ymm1, %ymm1
        vmovupd %ymm1, (%r8,%r10,8)
        add     $4, %r10
        cmp     %r11, %r10
        jb      .Lupd_vec

.Lupd_sc:
        cmp     %rsi, %r10
        jae     .Lnext_row

        .p2align 4
.Lupd_sc_loop:
        vmovsd  (%rdx,%r10,8), %xmm1
        vmulsd  %xmm2, %xmm1, %xmm1     # * s (low lane of xmm2)
        vaddsd  (%r8,%r10,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r8,%r10,8)
        inc     %r10
        cmp     %rsi, %r10
        jb      .Lupd_sc_loop

.Lnext_row:
        lea     (%rdx,%rsi,8), %rdx     # rdx += 8*n (next row of A)
        add     $8, %r9                 # next tmp[i]
        dec     %rdi
        jg      .Lrow

        vzeroupper
        ret
        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
