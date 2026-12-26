        .text
        .globl  mm3
        .type   mm3, @function

        # Generic inlined product:
        #   Z = X * Y, with dimensions p x q, q x r, and p x r.
        #
        # Input registers:
        #   rdi = p, r14 = q, r15 = r
        #   r9  = current X row, r12 = Y base, r10 = current Z row
        #   rax = X row stride in bytes
        #   rcx = Y and Z row stride in bytes
        #   r13 = r rounded down to a multiple of four
        #
        # Scratch registers:
        #   r8 = i, r11 = k, rsi = current Y row, rdx = j
        .macro  MM_PRODUCT
        xorl    %r8d, %r8d
.Lmm_i\@:
        vxorpd  %ymm3, %ymm3, %ymm3

        # Zero the current output row.
        xorl    %edx, %edx
        cmpq    %r13, %rdx
        jae     .Lmm_zero_tail\@
.Lmm_zero_vec\@:
        vmovupd %ymm3, (%r10,%rdx,8)
        addq    $4, %rdx
        cmpq    %r13, %rdx
        jb      .Lmm_zero_vec\@
.Lmm_zero_tail\@:
        cmpq    %r15, %rdx
        jae     .Lmm_zero_done\@
.Lmm_zero_scalar\@:
        vmovsd  %xmm3, (%r10,%rdx,8)
        incq    %rdx
        cmpq    %r15, %rdx
        jb      .Lmm_zero_scalar\@
.Lmm_zero_done\@:

        # Accumulate X[i][k] * Y[k][j] in increasing k order.
        xorl    %r11d, %r11d
        movq    %r12, %rsi
.Lmm_k\@:
        vbroadcastsd (%r9,%r11,8), %ymm0

        xorl    %edx, %edx
        cmpq    %r13, %rdx
        jae     .Lmm_update_tail\@
.Lmm_update_vec\@:
        vmovupd (%rsi,%rdx,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%r10,%rdx,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r10,%rdx,8)
        addq    $4, %rdx
        cmpq    %r13, %rdx
        jb      .Lmm_update_vec\@
.Lmm_update_tail\@:
        cmpq    %r15, %rdx
        jae     .Lmm_update_done\@
.Lmm_update_scalar\@:
        vmovsd  (%rsi,%rdx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%r10,%rdx,8), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r10,%rdx,8)
        incq    %rdx
        cmpq    %r15, %rdx
        jb      .Lmm_update_scalar\@
.Lmm_update_done\@:
        addq    %rcx, %rsi
        incq    %r11
        cmpq    %r14, %r11
        jb      .Lmm_k\@

        addq    %rax, %r9
        addq    %rcx, %r10
        incq    %r8
        cmpq    %rdi, %r8
        jb      .Lmm_i\@
        .endm

        .p2align 4
mm3:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $48, %rsp

        # Preserve all incoming dimension and E arguments.
        movq    %rdi, -40(%rbp)          # ni
        movq    %rsi, -48(%rbp)          # nj
        movq    %rdx, -56(%rbp)          # nk
        movq    %rcx, -64(%rbp)          # nl
        movq    %r8,  -72(%rbp)          # nm
        movq    %r9,  -80(%rbp)          # E

        # E = A * B: p = ni, q = nk, r = nj.
        movq    -40(%rbp), %rdi
        movq    -56(%rbp), %r14
        movq    -48(%rbp), %r15
        movq    16(%rbp), %r9            # A
        movq    24(%rbp), %r12           # B
        movq    -80(%rbp), %r10          # E
        movq    %r14, %rax
        shlq    $3, %rax
        movq    %r15, %rcx
        shlq    $3, %rcx
        movq    %r15, %r13
        andq    $-4, %r13
        MM_PRODUCT

        # F = C * D: p = nj, q = nm, r = nl.
        movq    -48(%rbp), %rdi
        movq    -72(%rbp), %r14
        movq    -64(%rbp), %r15
        movq    40(%rbp), %r9            # C
        movq    48(%rbp), %r12           # D
        movq    32(%rbp), %r10           # F
        movq    %r14, %rax
        shlq    $3, %rax
        movq    %r15, %rcx
        shlq    $3, %rcx
        movq    %r15, %r13
        andq    $-4, %r13
        MM_PRODUCT

        # G = E * F: p = ni, q = nj, r = nl.
        movq    -40(%rbp), %rdi
        movq    -48(%rbp), %r14
        movq    -64(%rbp), %r15
        movq    -80(%rbp), %r9           # E
        movq    32(%rbp), %r12           # F
        movq    56(%rbp), %r10           # G
        movq    %r14, %rax
        shlq    $3, %rax
        movq    %r15, %rcx
        shlq    $3, %rcx
        movq    %r15, %r13
        andq    $-4, %r13
        MM_PRODUCT

        vzeroupper
        addq    $48, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
