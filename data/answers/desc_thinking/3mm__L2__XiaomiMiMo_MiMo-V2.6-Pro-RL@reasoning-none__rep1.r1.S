        .text
        .globl  mm3
        .type   mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# SysV on entry:
#   rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
#   8(%rsp)=A  16=B  24=F  32=C  40=D  48=G

mm3:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $128, %rsp

        # After 6 pushes + 128 bytes, caller stack slots are +176(%rsp).
        movq    184(%rsp), %rax        # A
        movq    %rax, 8(%rsp)
        movq    192(%rsp), %rax        # B
        movq    %rax, 16(%rsp)
        movq    200(%rsp), %rax        # F
        movq    %rax, 24(%rsp)
        movq    208(%rsp), %rax        # C
        movq    %rax, 32(%rsp)
        movq    216(%rsp), %rax        # D
        movq    %rax, 40(%rsp)
        movq    224(%rsp), %rax        # G
        movq    %rax, 48(%rsp)
        movq    %r9, 0(%rsp)           # E

        # Dimensions in callee-saved registers (mm_mul only uses caller-saved).
        movq    %rdi, %rbp             # ni
        movq    %rsi, %rbx             # nj
        movq    %rdx, %r12             # nk
        movq    %rcx, %r13             # nl
        movq    %r8,  %r14             # nm

        # =============================================================
        # Stage 1:  F = C * D
        #   rows = nj, cols = nl, inner = nm, X = C, Y = D, M = F
        # =============================================================
        movq    %rbx, 64(%rsp)         # rows
        movq    %r13, 72(%rsp)         # cols
        movq    %r14, 80(%rsp)         # inner
        movq    32(%rsp), %rax         # X = C
        movq    %rax, 88(%rsp)
        movq    40(%rsp), %rax         # Y = D
        movq    %rax, 96(%rsp)
        movq    24(%rsp), %rax         # M = F
        movq    %rax, 104(%rsp)
        call    mm_mul

        # =============================================================
        # Stage 2:  E = A * B
        #   rows = ni, cols = nj, inner = nk, X = A, Y = B, M = E
        # =============================================================
        movq    %rbp, 64(%rsp)
        movq    %rbx, 72(%rsp)
        movq    %r12, 80(%rsp)
        movq    8(%rsp), %rax          # X = A
        movq    %rax, 88(%rsp)
        movq    16(%rsp), %rax         # Y = B
        movq    %rax, 96(%rsp)
        movq    0(%rsp), %rax          # M = E
        movq    %rax, 104(%rsp)
        call    mm_mul

        # =============================================================
        # Stage 3:  G = E * F
        #   rows = ni, cols = nl, inner = nj, X = E, Y = F, M = G
        # =============================================================
        movq    %rbp, 64(%rsp)
        movq    %r13, 72(%rsp)
        movq    %rbx, 80(%rsp)
        movq    0(%rsp), %rax          # X = E
        movq    %rax, 88(%rsp)
        movq    24(%rsp), %rax         # Y = F
        movq    %rax, 96(%rsp)
        movq    48(%rsp), %rax         # M = G
        movq    %rax, 104(%rsp)
        call    mm_mul

        addq    $128, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm3, .-mm3

# -----------------------------------------------------------------
# Internal helper  M(rows x cols) = X(rows x inner) * Y(inner x cols)
#
# Parameters placed in mm3's frame by the caller:
#   64(%rsp_mm3) = rows,  72 = cols,  80 = inner
#   88 = X base (row stride = inner)
#   96 = Y base (row stride = cols)
#  104 = M base (row stride = cols)
#
# Because of the 'call' (8 more bytes), the parameters appear at
# 72/80/88/96/104/112(%rsp) from mm_mul's point of view.
# Only caller-saved registers are clobbered.
# -----------------------------------------------------------------
mm_mul:
        movq    72(%rsp), %rax          # rows
        movq    80(%rsp), %r10          # cols (c)
        movq    88(%rsp), %rcx          # inner (b)

        movq    %rcx, %r8               # r8 = X row stride = b*8
        shl     $3, %r8
        movq    %r10, %r9               # r9 = Y/M row stride = c*8
        shl     $3, %r9

        movq    96(%rsp), %rsi          # X base
        movq    112(%rsp), %rdi         # M base

mm_row:
        testq   %rax, %rax
        jz      mm_done

        # Block of 4 columns
        movq    80(%rsp), %r10
        shrq    $2, %r10                # n4 = c >> 2
        xorq    %rdx, %rdx              # column byte offset in current row
        testq   %r10, %r10
        jz      mm_tail

mm_blk4:
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    104(%rsp), %r11         # yptr = Y base
        xorq    %rcx, %rcx              # p = 0
mm_blk4_in:
        vbroadcastsd (%rsi,%rcx,8), %ymm1
        vmovupd (%r11,%rdx), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    %r9, %r11
        incq    %rcx
        cmpq    88(%rsp), %rcx
        jne     mm_blk4_in
        vmovupd %ymm0, (%rdi,%rdx)
        addq    $32, %rdx
        decq    %r10
        jnz     mm_blk4

mm_tail:
        movq    80(%rsp), %r10
        andq    $3, %r10                # remaining columns (0..3)
        jz      mm_row_next

mm_tl:
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    104(%rsp), %r11
        xorq    %rcx, %rcx
mm_tl_in:
        vmovsd  (%rsi,%rcx,8), %xmm1
        vmulsd  (%r11,%rdx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    %r9, %r11
        incq    %rcx
        cmpq    88(%rsp), %rcx
        jne     mm_tl_in
        vmovsd  %xmm0, (%rdi,%rdx)
        addq    $8, %rdx
        decq    %r10
        jnz     mm_tl

mm_row_next:
        addq    %r9, %rdi               # next M row
        addq    %r8, %rsi               # next X row
        decq    %rax
        jnz     mm_row

mm_done:
        ret

        .section .note.GNU-stack,"",@progbits
