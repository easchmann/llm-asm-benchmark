        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbp
        pushq   %rbx
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # System V arguments:
        #   rdi = ni    rsi = nj    rdx = nk    rcx = nl
        #   xmm0 = alpha    xmm1 = beta
        #   r8 = tmp    r9 = A
        # after the five pushes:
        #   B = 48(%rsp)    C = 56(%rsp)    D = 64(%rsp)
        #
        # xmm0 (alpha) and xmm1 (beta) are never touched.
        # All other vector temporaries are xmm/ymm 2..5.

        movq    %rdi, %r13              # r13 = ni
        movq    %rsi, %r14              # r14 = nj
        movq    %rdx, %rbx              # rbx = nk
        movq    %rcx, %r15              # r15 = nl
        movq    %r9,  %rbp              # rbp = running pointer into A
        movq    %r8,  %r9               # r9  = running pointer into tmp

        movq    %r14, %r11
        salq    $3, %r11                # r11 = nj*8 (tmp row stride)

        # ============================================================
        # Phase 1:  tmp = alpha * A * B
        # loop order i -> k -> j, inner loop vectorised over j
        # ============================================================
        xorl    %eax, %eax              # i = 0
.Lp1_i:
        cmpq    %r13, %rax
        jge     .Lp2_ent

        # ---- zero tmp row i (nj doubles) ----
        movq    %r9, %rdi
        movq    %r14, %rcx
        vxorpd  %ymm2, %ymm2, %ymm2
        cmpq    $4, %rcx
        jb      .Lp1_z_tail
.Lp1_z_vec:
        vmovupd %ymm2, (%rdi)
        addq    $32, %rdi
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lp1_z_vec
.Lp1_z_tail:
        testq   %rcx, %rcx
        jz      .Lp1_z_done
.Lp1_z_s:
        movq    $0, (%rdi)              # IEEE +0.0
        addq    $8, %rdi
        decq    %rcx
        jnz     .Lp1_z_s
.Lp1_z_done:

        movq    48(%rsp), %r10          # r10 = running pointer into B
        xorl    %esi, %esi              # k = 0
.Lp1_k:
        cmpq    %rbx, %rsi
        jge     .Lp1_k_end

        # scal = alpha * A[i][k]
        vmovsd  (%rbp), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vmovddup %xmm2, %xmm3
        vinsertf128 $1, %xmm3, %ymm3, %ymm3      # ymm3 = scal x 4

        movq    %r9, %rdi               # tmp row i
        movq    %r14, %rcx              # count = nj
        cmpq    $4, %rcx
        jb      .Lp1_tail
.Lp1_vec:
        vmovupd (%r10), %ymm4           # B[k][j..]
        vmulpd  %ymm3, %ymm4, %ymm4     # scal * B
        vmovupd (%rdi), %ymm5           # tmp[j..]
        vaddpd  %ymm5, %ymm4, %ymm4     # + tmp
        vmovupd %ymm4, (%rdi)
        addq    $32, %rdi
        addq    $32, %r10
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lp1_vec
.Lp1_tail:
        testq   %rcx, %rcx
        jz      .Lp1_k_next
.Lp1_s:
        vmovsd  (%r10), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vmovsd  (%rdi), %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%rdi)
        addq    $8, %rdi
        addq    $8, %r10
        decq    %rcx
        jnz     .Lp1_s
.Lp1_k_next:
        addq    $8, %rbp                # next element along the A row
        incq    %rsi
        jmp     .Lp1_k
.Lp1_k_end:
        addq    %r11, %r9               # next row of tmp
        incq    %rax
        jmp     .Lp1_i

        # ============================================================
        # Phase 2:  D = beta*D + tmp*C
        # loop order i -> k -> j, inner loop vectorised over j
        # ============================================================
.Lp2_ent:
        movq    %r8, %r9                # r9  = running pointer into tmp
        movq    64(%rsp), %rbp          # rbp = running pointer into D
        movq    %r15, %rdx
        salq    $3, %rdx                # rdx = nl*8 (D and C row stride)

        xorl    %eax, %eax              # i = 0
.Lp2_i:
        cmpq    %r13, %rax
        jge     .Ldone

        # ---- D row i *= beta ----
        vmovddup %xmm1, %xmm4
        vinsertf128 $1, %xmm4, %ymm4, %ymm4      # ymm4 = beta x 4

        movq    %rbp, %rdi
        movq    %r15, %rcx              # count = nl
        cmpq    $4, %rcx
        jb      .Lp2_scl_tail
.Lp2_scl_vec:
        vmovupd (%rdi), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vmovupd %ymm5, (%rdi)
        addq    $32, %rdi
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lp2_scl_vec
.Lp2_scl_tail:
        testq   %rcx, %rcx
        jz      .Lp2_scl_done
.Lp2_scl_s:
        vmovsd  (%rdi), %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5
        vmovsd  %xmm5, (%rdi)
        addq    $8, %rdi
        decq    %rcx
        jnz     .Lp2_scl_s
.Lp2_scl_done:

        movq    56(%rsp), %r10          # r10 = running pointer into C
        xorl    %esi, %esi              # k = 0
.Lp2_k:
        cmpq    %r14, %rsi
        jge     .Lp2_k_end

        vmovsd  (%r9), %xmm2            # s = tmp[i][k]
        vmovddup %xmm2, %xmm3
        vinsertf128 $1, %xmm3, %ymm3, %ymm3      # ymm3 = s x 4

        movq    %rbp, %rdi              # D row i
        movq    %r15, %rcx              # count = nl
        cmpq    $4, %rcx
        jb      .Lp2_tail
.Lp2_vec:
        vmovupd (%r10), %ymm4           # C[k][j..]
        vmulpd  %ymm3, %ymm4, %ymm4     # s * C
        vmovupd (%rdi), %ymm5           # D[j..]
        vaddpd  %ymm5, %ymm4, %ymm4     # + D
        vmovupd %ymm4, (%rdi)
        addq    $32, %rdi
        addq    $32, %r10
        subq    $4, %rcx
        cmpq    $4, %rcx
        jae     .Lp2_vec
.Lp2_tail:
        testq   %rcx, %rcx
        jz      .Lp2_k_next
.Lp2_s:
        vmovsd  (%r10), %xmm4
        vmulsd  %xmm2, %xmm4, %xmm4
        vmovsd  (%rdi), %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%rdi)
        addq    $8, %rdi
        addq    $8, %r10
        decq    %rcx
        jnz     .Lp2_s
.Lp2_k_next:
        addq    $8, %r9                 # next element along the tmp row
        incq    %rsi
        jmp     .Lp2_k
.Lp2_k_end:
        addq    %rdx, %rbp              # next row of D
        incq    %rax
        jmp     .Lp2_i

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
