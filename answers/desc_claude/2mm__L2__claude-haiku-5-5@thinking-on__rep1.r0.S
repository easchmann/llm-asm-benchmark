# mm2: D = alpha * A * B * C + beta * D
# System V AMD64 ABI, GNU as, AT&T syntax.
#
# Arguments:
#   rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta,
#   r8=tmp, r9=A, 8(%rsp)=B, 16(%rsp)=C, 24(%rsp)=D (at entry)
#
# Stage 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
# Stage 2: D[i][l]   = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
#
# Uses only scalar SSE2 and integer instructions. No calls are made,
# and only caller-saved registers are clobbered, so no pushes are needed.

        .text
        .globl  mm2
        .type   mm2, @function

# Frame layout (relative to %rsp after "sub $96, %rsp"):
#   0  ni
#   8  nj
#   16 nk
#   24 nl
#   32 tmp
#   40 A
#   48 B
#   56 C
#   64 D
#   72 A_row      (stage 1, current row of A)
#   80 tmp_row    (current row of tmp)
#   88 D_row      (stage 2, current row of D)
#
# Entry-stack arguments B, C, D live at 104, 112, 120 after the sub.

mm2:
        sub     $96, %rsp

        # Save scalar arguments to the frame.
        mov     %rdi, 0(%rsp)
        mov     %rsi, 8(%rsp)
        mov     %rdx, 16(%rsp)
        mov     %rcx, 24(%rsp)
        mov     %r8,  32(%rsp)
        mov     %r9,  40(%rsp)
        mov     104(%rsp), %rax
        mov     %rax, 48(%rsp)          # B
        mov     112(%rsp), %rax
        mov     %rax, 56(%rsp)          # C
        mov     120(%rsp), %rax
        mov     %rax, 64(%rsp)          # D

        movapd  %xmm0, %xmm14           # xmm14 = alpha
        movapd  %xmm1, %xmm15           # xmm15 = beta

        # ------------------------------------------------------------
        # Stage 1: tmp = alpha * A * B      (tmp is ni x nj)
        # ------------------------------------------------------------
        xorl    %r10d, %r10d            # i = 0
s1_i:
        cmpq    0(%rsp), %r10           # i < ni ?
        jge     s1_done

        # A_row = A + i*nk*8
        mov     %r10, %rax
        imulq   16(%rsp), %rax
        shlq    $3, %rax
        addq    40(%rsp), %rax
        mov     %rax, 72(%rsp)

        # tmp_row = tmp + i*nj*8
        mov     %r10, %rax
        imulq   8(%rsp), %rax
        shlq    $3, %rax
        addq    32(%rsp), %rax
        mov     %rax, 80(%rsp)

        xorl    %r11d, %r11d            # j = 0
s1_j:
        cmpq    8(%rsp), %r11           # j < nj ?
        jge     s1_j_end

        pxor    %xmm2, %xmm2            # acc = 0

        mov     72(%rsp), %rsi          # A_ptr = A_row
        mov     48(%rsp), %rdi
        leaq    (%rdi, %r11, 8), %rdi   # B_ptr = B + j*8
        mov     8(%rsp), %r9
        shlq    $3, %r9                 # B stride = nj*8
        mov     16(%rsp), %rcx          # k count = nk

s1_k:
        test    %rcx, %rcx
        jz      s1_k_end
        movsd   (%rsi), %xmm3           # A[i][k]
        mulsd   (%rdi), %xmm3           # * B[k][j]
        addsd   %xmm3, %xmm2
        addq    $8, %rsi
        addq    %r9, %rdi
        decq    %rcx
        jmp     s1_k
s1_k_end:

        mulsd   %xmm14, %xmm2           # acc *= alpha
        mov     80(%rsp), %rax
        leaq    (%rax, %r11, 8), %rax
        movsd   %xmm2, (%rax)           # tmp[i][j] = acc

        incq    %r11
        jmp     s1_j
s1_j_end:
        incq    %r10
        jmp     s1_i
s1_done:

        # ------------------------------------------------------------
        # Stage 2: D = beta * D + tmp * C   (D is ni x nl)
        # ------------------------------------------------------------
        xorl    %r10d, %r10d            # i = 0
s2_i:
        cmpq    0(%rsp), %r10           # i < ni ?
        jge     s2_done

        # tmp_row = tmp + i*nj*8
        mov     %r10, %rax
        imulq   8(%rsp), %rax
        shlq    $3, %rax
        addq    32(%rsp), %rax
        mov     %rax, 80(%rsp)

        # D_row = D + i*nl*8
        mov     %r10, %rax
        imulq   24(%rsp), %rax
        shlq    $3, %rax
        addq    64(%rsp), %rax
        mov     %rax, 88(%rsp)

        xorl    %r11d, %r11d            # l = 0
s2_l:
        cmpq    24(%rsp), %r11          # l < nl ?
        jge     s2_l_end

        # acc = beta * D[i][l]
        mov     88(%rsp), %rax
        leaq    (%rax, %r11, 8), %rax
        movsd   (%rax), %xmm2
        mulsd   %xmm15, %xmm2

        mov     80(%rsp), %rsi          # tmp_ptr = tmp_row
        mov     56(%rsp), %rdi
        leaq    (%rdi, %r11, 8), %rdi   # C_ptr = C + l*8
        mov     8(%rsp), %rcx           # count = nj
        mov     24(%rsp), %r9
        shlq    $3, %r9                 # C stride = nl*8

s2_j:
        test    %rcx, %rcx
        jz      s2_j_end
        movsd   (%rsi), %xmm3           # tmp[i][j]
        mulsd   (%rdi), %xmm3           # * C[j][l]
        addsd   %xmm3, %xmm2
        addq    $8, %rsi
        addq    %r9, %rdi
        decq    %rcx
        jmp     s2_j
s2_j_end:

        mov     88(%rsp), %rax
        leaq    (%rax, %r11, 8), %rax
        movsd   %xmm2, (%rax)           # D[i][l] = acc

        incq    %r11
        jmp     s2_l
s2_l_end:
        incq    %r10
        jmp     s2_i
s2_done:

        add     $96, %rsp
        ret

        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
