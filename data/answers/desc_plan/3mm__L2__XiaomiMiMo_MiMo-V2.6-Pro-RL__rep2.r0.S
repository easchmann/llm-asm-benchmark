#
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
#   G = (A*B) * (C*D)   (all row-major)
#
#   E = A*B   (ni x nk * nk x nj   -> ni x nj)
#   F = C*D   (nj x nm * nm x nl   -> nj x nl)
#   G = E*F   (ni x nj * nj x nl   -> ni x nl)
#
# GNU as, AT&T syntax, x86-64 System V, SSE2/AVX/AVX2 only (no FMA, no AVX-512),
# no function calls at all.
#

        .text
        .globl  mm3
        .type   mm3, @function
        .p2align 4
mm3:
        # ---------- prologue: save callee-saved regs, make scratch area ----------
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $88, %rsp

        # rsp now = entry_rsp - 136
        #   [rsp+0]=ni [rsp+8]=nj [rsp+16]=nk [rsp+24]=nl [rsp+32]=nm [rsp+40]=E
        #   A=[rsp+144] B=[rsp+152] F=[rsp+160] C=[rsp+168] D=[rsp+176] G=[rsp+184]
        movq    %rdi, 0(%rsp)           # ni
        movq    %rsi, 8(%rsp)           # nj
        movq    %rdx, 16(%rsp)          # nk
        movq    %rcx, 24(%rsp)          # nl
        movq    %r8,  32(%rsp)          # nm
        movq    %r9,  40(%rsp)          # E

        # =====================================================================
        # Phase 1 :  E = A * B
        #   p = ni, q = nk, r = nj, X = A, Y = B, O = E
        #   SX = 8*nk, SY = 8*nj
        # =====================================================================
        movq    0(%rsp), %r14           # rows_left = p = ni
        movq    8(%rsp), %r15           # r = nj
        movq    16(%rsp), %r8           # q = nk
        movq    16(%rsp), %r13
        shlq    $3, %r13                # SX = 8*nk
        movq    8(%rsp), %r9
        shlq    $3, %r9                 # SY = 8*nj
        movq    144(%rsp), %r10         # pxrow -> A
        movq    152(%rsp), %r12         # Ybase -> B
        movq    40(%rsp), %rax          # po    -> E

p1_rows:
        movq    %r15, %rdi              # rem = r
        movq    %r12, %rcx              # py  = Ybase
p1_bulk:
        cmpq    $8, %rdi
        jb      p1_bulk_done
        movq    %r10, %rdx              # pxc = pxrow
        movq    %rcx, %rsi              # pyk = py
        movq    %r8,  %r11              # kcnt = q
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
p1_bulk_k:
        vmovupd (%rsi), %ymm2
        vmovupd 32(%rsi), %ymm3
        vbroadcastsd (%rdx), %ymm4
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %rdx
        addq    %r9, %rsi
        decq    %r11
        jnz     p1_bulk_k
        vmovupd %ymm0, (%rax)
        vmovupd %ymm1, 32(%rax)
        addq    $64, %rax
        addq    $64, %rcx
        subq    $8, %rdi
        jmp     p1_bulk
p1_bulk_done:
        # ---- one 4-wide block if >= 4 columns left ----
        cmpq    $4, %rdi
        jb      p1_four_done
        movq    %r10, %rdx
        movq    %rcx, %rsi
        movq    %r8,  %r11
        vxorpd  %ymm0, %ymm0, %ymm0
p1_four_k:
        vmovupd (%rsi), %ymm2
        vbroadcastsd (%rdx), %ymm4
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $8, %rdx
        addq    %r9, %rsi
        decq    %r11
        jnz     p1_four_k
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        addq    $32, %rcx
        subq    $4, %rdi
p1_four_done:
        # ---- scalar tail : 0..3 columns ----
        testq   %rdi, %rdi
        jz      p1_row_done
p1_scalar:
        movq    %r10, %rdx
        movq    %rcx, %rsi
        movq    %r8,  %r11
        vxorpd  %xmm0, %xmm0, %xmm0
p1_scalar_k:
        vmovsd  (%rdx), %xmm2
        vmovsd  (%rsi), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    $8, %rdx
        addq    %r9, %rsi
        decq    %r11
        jnz     p1_scalar_k
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax
        addq    $8, %rcx
        decq    %rdi
        jnz     p1_scalar
p1_row_done:
        addq    %r13, %r10              # next row of A
        decq    %r14
        jnz     p1_rows

        # =====================================================================
        # Phase 2 :  F = C * D
        #   p = nj, q = nm, r = nl, X = C, Y = D, O = F
        #   SX = 8*nm, SY = 8*nl
        # =====================================================================
        movq    8(%rsp), %r14           # rows_left = p = nj
        movq    24(%rsp), %r15          # r = nl
        movq    32(%rsp), %r8           # q = nm
        movq    32(%rsp), %r13
        shlq    $3, %r13                # SX = 8*nm
        movq    24(%rsp), %r9
        shlq    $3, %r9                 # SY = 8*nl
        movq    168(%rsp), %r10         # pxrow -> C
        movq    176(%rsp), %r12         # Ybase -> D
        movq    160(%rsp), %rax         # po    -> F

p2_rows:
        movq    %r15, %rdi
        movq    %r12, %rcx
p2_bulk:
        cmpq    $8, %rdi
        jb      p2_bulk_done
        movq    %r10, %rdx
        movq    %rcx, %rsi
        movq    %r8,  %r11
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
p2_bulk_k:
        vmovupd (%rsi), %ymm2
        vmovupd 32(%rsi), %ymm3
        vbroadcastsd (%rdx), %ymm4
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %rdx
        addq    %r9, %rsi
        decq    %r11
        jnz     p2_bulk_k
        vmovupd %ymm0, (%rax)
        vmovupd %ymm1, 32(%rax)
        addq    $64, %rax
        addq    $64, %rcx
        subq    $8, %rdi
        jmp     p2_bulk
p2_bulk_done:
        cmpq    $4, %rdi
        jb      p2_four_done
        movq    %r10, %rdx
        movq    %rcx, %rsi
        movq    %r8,  %r11
        vxorpd  %ymm0, %ymm0, %ymm0
p2_four_k:
        vmovupd (%rsi), %ymm2
        vbroadcastsd (%rdx), %ymm4
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $8, %rdx
        addq    %r9, %rsi
        decq    %r11
        jnz     p2_four_k
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        addq    $32, %rcx
        subq    $4, %rdi
p2_four_done:
        testq   %rdi, %rdi
        jz      p2_row_done
p2_scalar:
        movq    %r10, %rdx
        movq    %rcx, %rsi
        movq    %r8,  %r11
        vxorpd  %xmm0, %xmm0, %xmm0
p2_scalar_k:
        vmovsd  (%rdx), %xmm2
        vmovsd  (%rsi), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    $8, %rdx
        addq    %r9, %rsi
        decq    %r11
        jnz     p2_scalar_k
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax
        addq    $8, %rcx
        decq    %rdi
        jnz     p2_scalar
p2_row_done:
        addq    %r13, %r10              # next row of C
        decq    %r14
        jnz     p2_rows

        # =====================================================================
        # Phase 3 :  G = E * F
        #   p = ni, q = nj, r = nl, X = E, Y = F, O = G
        #   SX = 8*nj, SY = 8*nl
        # =====================================================================
        movq    0(%rsp), %r14           # rows_left = p = ni
        movq    24(%rsp), %r15          # r = nl
        movq    8(%rsp), %r8            # q = nj
        movq    8(%rsp), %r13
        shlq    $3, %r13                # SX = 8*nj
        movq    24(%rsp), %r9
        shlq    $3, %r9                 # SY = 8*nl
        movq    40(%rsp), %r10          # pxrow -> E
        movq    160(%rsp), %r12         # Ybase -> F
        movq    184(%rsp), %rax         # po    -> G

p3_rows:
        movq    %r15, %rdi
        movq    %r12, %rcx
p3_bulk:
        cmpq    $8, %rdi
        jb      p3_bulk_done
        movq    %r10, %rdx
        movq    %rcx, %rsi
        movq    %r8,  %r11
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
p3_bulk_k:
        vmovupd (%rsi), %ymm2
        vmovupd 32(%rsi), %ymm3
        vbroadcastsd (%rdx), %ymm4
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $8, %rdx
        addq    %r9, %rsi
        decq    %r11
        jnz     p3_bulk_k
        vmovupd %ymm0, (%rax)
        vmovupd %ymm1, 32(%rax)
        addq    $64, %rax
        addq    $64, %rcx
        subq    $8, %rdi
        jmp     p3_bulk
p3_bulk_done:
        cmpq    $4, %rdi
        jb      p3_four_done
        movq    %r10, %rdx
        movq    %rcx, %rsi
        movq    %r8,  %r11
        vxorpd  %ymm0, %ymm0, %ymm0
p3_four_k:
        vmovupd (%rsi), %ymm2
        vbroadcastsd (%rdx), %ymm4
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $8, %rdx
        addq    %r9, %rsi
        decq    %r11
        jnz     p3_four_k
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        addq    $32, %rcx
        subq    $4, %rdi
p3_four_done:
        testq   %rdi, %rdi
        jz      p3_row_done
p3_scalar:
        movq    %r10, %rdx
        movq    %rcx, %rsi
        movq    %r8,  %r11
        vxorpd  %xmm0, %xmm0, %xmm0
p3_scalar_k:
        vmovsd  (%rdx), %xmm2
        vmovsd  (%rsi), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        addq    $8, %rdx
        addq    %r9, %rsi
        decq    %r11
        jnz     p3_scalar_k
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax
        addq    $8, %rcx
        decq    %rdi
        jnz     p3_scalar
p3_row_done:
        addq    %r13, %r10              # next row of E
        decq    %r14
        jnz     p3_rows

        # --------------------------- epilogue ------------------------------
        vzeroupper
        addq    $88, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
