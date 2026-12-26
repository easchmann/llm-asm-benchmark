        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        #--------------------------------------------------------------
        # ABI:
        #   rdi = ni   rsi = nj   rdx = nk   rcx = nl
        #   xmm0 = alpha   xmm1 = beta
        #   r8 = tmp   r9 = A
        #   B, C, D on the stack (see frame layout below)
        #
        # algorithm:
        #   tmp = alpha * A * B        (bl, 4 rows of A at a time)
        #   D   = beta * D + tmp * C
        #   column edges handled with a scalar tail loop
        #--------------------------------------------------------------
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $0xF0, %rsp

        # stack frame:
        #   0x00 nj   0x08 nk   0x10 nl   0x18 AS   0x20 TS   0x28 CS
        #   0x30 B    0x38 C    0x40 D    0x48 A    0x50 tmp
        #   0x58 rowsleft   0x60 rows in this block   0x68 js_top  0x70 ls_top
        #   0x78 alpha      0x80 beta
        #   0x88..0xA0 A row pointers, 0xA8..0xC0 tmp row pointers,
        #   0xC8..0xE0 D row pointers
        #   args: 0x128 = B, 0x130 = C, 0x138 = D
        #--------------------------------------------------------------
        vbroadcastsd %xmm0, %ymm15          # alpha broadcast
        vbroadcastsd %xmm1, %ymm14          # beta  broadcast
        vmovsd   %xmm0, 0x78(%rsp)          # alpha scalar
        vmovsd   %xmm1, 0x80(%rsp)          # beta  scalar

        movq    %rdi, 0x58(%rsp)            # rows remaining = ni
        movq    %rsi, 0x00(%rsp)            # nj
        movq    %rdx, 0x08(%rsp)            # nk
        movq    %rcx, 0x10(%rsp)            # nl
        movq    %r8,  0x50(%rsp)            # tmp (current block row 0)
        movq    %r9,  0x48(%rsp)            # A   (current block row 0)

        movq    0x128(%rsp), %rax
        movq    %rax, 0x30(%rsp)            # B
        movq    0x130(%rsp), %rax
        movq    %rax, 0x38(%rsp)            # C
        movq    0x138(%rsp), %rax
        movq    %rax, 0x40(%rsp)            # D (current block row 0)

        movq    %rsi, %rax
        andq    $-4, %rax
        movq    %rax, 0x68(%rsp)            # js_top = nj & ~3
        movq    %rcx, %rax
        andq    $-4, %rax
        movq    %rax, 0x70(%rsp)            # ls_top = nl & ~3

        movq    %rdx, %rax
        shlq    $3, %rax
        movq    %rax, 0x18(%rsp)            # AS = nk*8  (A row stride)
        movq    %rsi, %rax
        shlq    $3, %rax
        movq    %rax, 0x20(%rsp)            # TS = nj*8  (B, tmp row stride)
        movq    %rcx, %rax
        shlq    $3, %rax
        movq    %rax, 0x28(%rsp)            # CS = nl*8  (C, D row stride)

        #================  blocks of 4 rows of A / tmp / D =============
.Lblk4:
        movq    0x58(%rsp), %rax
        cmpq    $4, %rax
        jl      .Ltail_start
        movq    $4, 0x60(%rsp)

        # A row pointers of the block
        movq    0x48(%rsp), %r8
        movq    0x18(%rsp), %rax
        leaq    (%r8,%rax), %r9
        leaq    (%r9,%rax), %r10
        leaq    (%r10,%rax), %r11
        movq    %r8,  0x88(%rsp)
        movq    %r9,  0x90(%rsp)
        movq    %r10, 0x98(%rsp)
        movq    %r11, 0xA0(%rsp)

        # tmp row pointers of the block
        movq    0x50(%rsp), %rbx
        movq    0x20(%rsp), %rax
        leaq    (%rbx,%rax), %rcx
        leaq    (%rcx,%rax), %rdx
        leaq    (%rdx,%rax), %rdi
        movq    %rbx, 0xA8(%rsp)
        movq    %rcx, 0xB0(%rsp)
        movq    %rdx, 0xB8(%rsp)
        movq    %rdi, 0xC0(%rsp)

        #---------------- stage 1: tmp = alpha * A * B -----------------
        movq    0x68(%rsp), %rsi            # js_top
        movq    0x08(%rsp), %r13            # nk
        movq    0x20(%rsp), %r14            # TS
        xorl    %eax, %eax                  # j  (element index)
        jmp     .Ls1_4_jcond
.Ls1_4_j:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        movq    0x30(%rsp), %rbp
        leaq    (%rbp,%rax,8), %rbp         # B[0][j]
        xorl    %r12d, %r12d                # k
        jmp     .Ls1_4_kcond
.Ls1_4_k:
        vmovupd (%rbp), %ymm4               # B[k][j .. j+3]
        vbroadcastsd (%r8, %r12,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vbroadcastsd (%r9, %r12,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vbroadcastsd (%r10,%r12,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vbroadcastsd (%r11,%r12,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    %r14, %rbp                  # next row of B (TS)
        incq    %r12
.Ls1_4_kcond:
        cmpq    %r13, %r12
        jl      .Ls1_4_k
        vmulpd  %ymm15, %ymm0, %ymm0        # * alpha
        vmulpd  %ymm15, %ymm1, %ymm1
        vmulpd  %ymm15, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm3, %ymm3
        vmovupd %ymm0, (%rbx,%rax,8)
        vmovupd %ymm1, (%rcx,%rax,8)
        vmovupd %ymm2, (%rdx,%rax,8)
        vmovupd %ymm3, (%rdi,%rax,8)
        addq    $4, %rax
.Ls1_4_jcond:
        cmpq    %rsi, %rax
        jl      .Ls1_4_j

        #------------ stage 1: scalar tail columns (nj % 4) -----------
.Ls1_tail:
        movq    0x68(%rsp), %r14            # jt = js_top
        jmp     .Ls1t_jcond
.Ls1t_j:
        xorl    %r11d, %r11d                # row inside the block
        jmp     .Ls1t_rowcond
.Ls1t_row:
        movq    0x88(%rsp,%r11,8), %r8      # A[row]
        movq    0xA8(%rsp,%r11,8), %r15     # tmp[row]
        movq    0x30(%rsp), %rbp
        leaq    (%rbp,%r14,8), %rbp         # B[0][jt]
        vxorpd  %xmm0, %xmm0, %xmm0
        xorl    %r12d, %r12d                # k
        jmp     .Ls1t_kcond
.Ls1t_k:
        vmovsd  (%r8,%r12,8), %xmm1
        vmulsd  (%rbp), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    0x20(%rsp), %rbp            # next B row (TS)
        incq    %r12
.Ls1t_kcond:
        cmpq    0x08(%rsp), %r12            # nk
        jl      .Ls1t_k
        vmulsd  0x78(%rsp), %xmm0, %xmm0    # * alpha
        vmovsd  %xmm0, (%r15,%r14,8)        # tmp[row][jt]
        incq    %r11
.Ls1t_rowcond:
        cmpq    0x60(%rsp), %r11            # rows in this block
        jl      .Ls1t_row
        incq    %r14
.Ls1t_jcond:
        cmpq    0x00(%rsp), %r14            # nj
        jl      .Ls1t_j

        cmpq    $4, 0x60(%rsp)
        jne     .Ls2_1

        #---------------- stage 2: D = beta*D + tmp*C -----------------
.Ls2_4:
        movq    0x50(%rsp), %r8             # tmp row pointers
        movq    0x20(%rsp), %rax
        leaq    (%r8,%rax), %r9
        leaq    (%r9,%rax), %r10
        leaq    (%r10,%rax), %r11
        movq    0x40(%rsp), %rbx            # D row pointers
        movq    0x28(%rsp), %rax
        leaq    (%rbx,%rax), %rcx
        leaq    (%rcx,%rax), %rdx
        leaq    (%rdx,%rax), %rdi
        movq    %rbx, 0xC8(%rsp)
        movq    %rcx, 0xD0(%rsp)
        movq    %rdx, 0xD8(%rsp)
        movq    %rdi, 0xE0(%rsp)

        movq    0x38(%rsp), %r15            # C base
        movq    0x70(%rsp), %rsi            # ls_top
        movq    0x00(%rsp), %r13            # nj
        movq    0x28(%rsp), %r14            # CS
        xorl    %eax, %eax                  # l
        jmp     .Ls2_4_lcond
.Ls2_4_l:
        vmovupd (%rbx,%rax,8), %ymm0
        vmulpd  %ymm14, %ymm0, %ymm0        # beta * D
        vmovupd (%rcx,%rax,8), %ymm1
        vmulpd  %ymm14, %ymm1, %ymm1
        vmovupd (%rdx,%rax,8), %ymm2
        vmulpd  %ymm14, %ymm2, %ymm2
        vmovupd (%rdi,%rax,8), %ymm3
        vmulpd  %ymm14, %ymm3, %ymm3
        leaq    (%r15,%rax,8), %rbp         # C[0][l]
        xorl    %r12d, %r12d                # j
        jmp     .Ls2_4_jcond
.Ls2_4_j:
        vmovupd (%rbp), %ymm4               # C[j][l .. l+3]
        vbroadcastsd (%r8, %r12,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        vbroadcastsd (%r9, %r12,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vbroadcastsd (%r10,%r12,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm2, %ymm2
        vbroadcastsd (%r11,%r12,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        addq    %r14, %rbp                  # next C row (CS)
        incq    %r12
.Ls2_4_jcond:
        cmpq    %r13, %r12
        jl      .Ls2_4_j
        vmovupd %ymm0, (%rbx,%rax,8)
        vmovupd %ymm1, (%rcx,%rax,8)
        vmovupd %ymm2, (%rdx,%rax,8)
        vmovupd %ymm3, (%rdi,%rax,8)
        addq    $4, %rax
.Ls2_4_lcond:
        cmpq    %rsi, %rax
        jl      .Ls2_4_l

        #------------ stage 2: scalar tail columns (nl % 4) -----------
.Ls2_tail:
        movq    0x70(%rsp), %r14            # lt = ls_top
        jmp     .Ls2t_lcond
.Ls2t_l:
        xorl    %r11d, %r11d                # row inside the block
        jmp     .Ls2t_rowcond
.Ls2t_row:
        movq    0xA8(%rsp,%r11,8), %r8      # tmp[row]
        movq    0xC8(%rsp,%r11,8), %r15     # D[row]
        movq    0x38(%rsp), %rbp
        leaq    (%rbp,%r14,8), %rbp         # C[0][lt]
        vmovsd  (%r15,%r14,8), %xmm0
        vmulsd  0x80(%rsp), %xmm0, %xmm0    # beta * D[row][lt]
        xorl    %r12d, %r12d                # j
        jmp     .Ls2t_jcond
.Ls2t_j:
        vmovsd  (%r8,%r12,8), %xmm1
        vmulsd  (%rbp), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    0x28(%rsp), %rbp            # next C row (CS)
        incq    %r12
.Ls2t_jcond:
        cmpq    0x00(%rsp), %r12            # nj
        jl      .Ls2t_j
        vmovsd  %xmm0, (%r15,%r14,8)        # D[row][lt]
        incq    %r11
.Ls2t_rowcond:
        cmpq    0x60(%rsp), %r11
        jl      .Ls2t_row
        incq    %r14
.Ls2t_lcond:
        cmpq    0x10(%rsp), %r14            # nl
        jl      .Ls2t_l

        cmpq    $4, 0x60(%rsp)
        jne     .Ltail_advance

        # advance the 4-row block
.Lblk_advance:
        movq    0x48(%rsp), %rax
        addq    0x18(%rsp), %rax
        movq    %rax, 0x48(%rsp)            # A  += 4*AS
        movq    0x50(%rsp), %rax
        addq    0x20(%rsp), %rax
        movq    %rax, 0x50(%rsp)            # tmp += 4*TS
        movq    0x40(%rsp), %rax
        addq    0x28(%rsp), %rax
        movq    %rax, 0x40(%rsp)            # D  += 4*CS
        movq    0x58(%rsp), %rax
        subq    $4, %rax
        movq    %rax, 0x58(%rsp)
        jmp     .Lblk4

        #================= remaining 1..3 rows (one at a time) =========
.Ltail_start:
        movq    $1, 0x60(%rsp)
.Ltail_row:
        movq    0x58(%rsp), %rax
        testq   %rax, %rax
        jle     .Ldone

        movq    0x48(%rsp), %r8
        movq    %r8, 0x88(%rsp)             # A row 0
        movq    0x50(%rsp), %rbx
        movq    %rbx, 0xA8(%rsp)            # tmp row 0

        # ----- stage 1, one row -----
        movq    0x68(%rsp), %rsi            # js_top
        movq    0x08(%rsp), %r13            # nk
        movq    0x20(%rsp), %r14            # TS
        xorl    %eax, %eax                  # j
        jmp     .Ls1_1_jcond
.Ls1_1_j:
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    0x30(%rsp), %rbp
        leaq    (%rbp,%rax,8), %rbp         # B[0][j]
        xorl    %r12d, %r12d                # k
        jmp     .Ls1_1_kcond
.Ls1_1_k:
        vmovupd (%rbp), %ymm4
        vbroadcastsd (%r8,%r12,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq    %r14, %rbp
        incq    %r12
.Ls1_1_kcond:
        cmpq    %r13, %r12
        jl      .Ls1_1_k
        vmulpd  %ymm15, %ymm0, %ymm0        # * alpha
        vmovupd %ymm0, (%rbx,%rax,8)        # tmp[row][j]
        addq    $4, %rax
.Ls1_1_jcond:
        cmpq    %rsi, %rax
        jl      .Ls1_1_j
        jmp     .Ls1_tail

        # ----- stage 2, one row -----
.Ls2_1:
        movq    0x50(%rsp), %r8
        movq    %r8, 0xA8(%rsp)             # tmp row 0
        movq    0x40(%rsp), %rbx
        movq    %rbx, 0xC8(%rsp)            # D row 0
        movq    0x38(%rsp), %r15            # C
        movq    0x70(%rsp), %rsi            # ls_top
        movq    0x00(%rsp), %r13            # nj
        movq    0x28(%rsp), %r14            # CS
        xorl    %eax, %eax                  # l
        jmp     .Ls2_1_lcond
.Ls2_1_l:
        vmovupd (%rbx,%rax,8), %ymm0
        vmulpd  %ymm14, %ymm0, %ymm0        # beta * D[row][l]
        leaq    (%r15,%rax,8), %rbp         # C[0][l]
        xorl    %r12d, %r12d                # j
        jmp     .Ls2_1_jcond
.Ls2_1_j:
        vmovupd (%rbp), %ymm4
        vbroadcastsd (%r8,%r12,8), %ymm5
        vmulpd  %ymm4, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm0, %ymm0
        addq    %r14, %rbp
        incq    %r12
.Ls2_1_jcond:
        cmpq    %r13, %r12
        jl      .Ls2_1_j
        vmovupd %ymm0, (%rbx,%rax,8)        # D[row][l]
        addq    $4, %rax
.Ls2_1_lcond:
        cmpq    %rsi, %rax
        jl      .Ls2_1_l
        jmp     .Ls2_tail

        # advance the single row
.Ltail_advance:
        movq    0x48(%rsp), %rax
        addq    0x18(%rsp), %rax
        movq    %rax, 0x48(%rsp)            # A  += AS
        movq    0x50(%rsp), %rax
        addq    0x20(%rsp), %rax
        movq    %rax, 0x50(%rsp)            # tmp += TS
        movq    0x40(%rsp), %rax
        addq    0x28(%rsp), %rax
        movq    %rax, 0x40(%rsp)            # D  += CS
        movq    0x58(%rsp), %rax
        decq    %rax
        movq    %rax, 0x58(%rsp)
        jmp     .Ltail_row

.Ldone:
        vzeroupper
        addq    $0xF0, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
