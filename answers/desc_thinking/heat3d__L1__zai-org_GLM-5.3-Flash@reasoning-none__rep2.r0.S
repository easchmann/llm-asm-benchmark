# ---------------------------------------------------------------------------
# void heat3d(long tsteps, long n, double *A, double *B)
#
# 7-point 3-D heat stencil (x86-64 System V, GNU as, AT&T syntax).
# Per time step:  B <- stencil(A);  A <- stencil(B)
#
#   out[c] = in[i][j][k]
#          + 0.125*(in[i+1][j][k] - 2*in[c] + in[i-1][j][k])
#          + 0.125*(in[i][j+1][k] - 2*in[c] + in[i][j-1][k])
#          + 0.125*(in[i][j][k+1] - 2*in[c] + in[i][j][k-1])
#
# Interior points only (1 <= i,j,k <= n-2); boundaries of both arrays fixed.
# Layout: (i*n + j)*n + k.  k dimension is vectorized: AVX 4-wide when
# available at runtime (falling back to SSE2 2-wide otherwise), scalar
# remainder.  Operation order matches the expression exactly.  No calls.
# ---------------------------------------------------------------------------

        .text
        .globl  heat3d
        .p2align 4
        .type   heat3d, @function
heat3d:
        .byte   0xf3, 0x0f, 0x1e, 0xfa  # endbr64 (harmless nop without CET)
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp

        # stack slots:  0(%rsp) = current source array
        #               8(%rsp) = current destination array
        #              16(%rsp) = remaining half-steps (two per time step)
        movq    %rdx, (%rsp)
        movq    %rcx, 8(%rsp)
        movq    %rdi, %rax
        addq    %rax, %rax
        movq    %rax, 16(%rsp)
        testq   %rax, %rax
        jz      .Lepi                   # tsteps == 0: nothing to do

        # r8  = n*8    : byte distance between k-rows (row stride)
        # r9  = n*n*8  : byte distance between i-planes (plane stride)
        # r11 = 8*(n-1): exclusive byte offset just past interior k in a row
        movq    %rsi, %r8
        shlq    $3, %r8
        movq    %rsi, %r9
        imulq   %rsi, %r9
        shlq    $3, %r9
        leaq    -8(%r8), %r11

        # --- runtime AVX check: CPU.AVX + OSXSAVE + OS saves YMM state ---
        movl    $1, %eax
        cpuid
        andl    $0x18000000, %ecx       # OSXSAVE | AVX
        cmpl    $0x18000000, %ecx
        jne     .Lnoavx
        xorl    %ecx, %ecx
        .byte   0x0f, 0x01, 0xd0        # xgetbv: XCR0 -> edx:eax
        andl    $0x6, %eax              # XMM (bit1) and YMM (bit2) enabled
        cmpl    $0x6, %eax
        jne     .Lnoavx

        # r10 = 8 + (8*(n-2) & -32): exclusive byte end of the 4-wide k loop
        movq    %r8, %r10
        subq    $16, %r10
        andq    $-32, %r10
        addq    $8, %r10
        vbroadcastsd .Lc_e(%rip), %ymm8
        jmp     .Lploop_v

.Lnoavx:
        # r10 = 8 + (8*(n-2) & -16): exclusive byte end of the 2-wide k loop
        movq    %r8, %r10
        subq    $16, %r10
        andq    $-16, %r10
        addq    $8, %r10
        movapd  .Lc_e2(%rip), %xmm2

# ======================= SSE2 path: 2 doubles / iter =======================
.Lploop_s:
        movq    (%rsp), %r12
        addq    %r9, %r12               # source plane i=1
        movq    8(%rsp), %r13
        addq    %r9, %r13               # dest   plane i=1
        movq    %r8, %rdi
        subq    $16, %rdi
        shrq    $3, %rdi                # rdi = n-2 (interior planes)
.Li_s:
        leaq    (%r12,%r9), %rsi
        subq    %r8, %rsi               # rsi = exclusive end of interior rows
        movq    %r12, %r14
        addq    %r8, %r14               # source row j=1
        movq    %r13, %r15
        addq    %r8, %r15               # dest   row j=1
.Lj_s:
        # neighbour row bases (relative to centre row r14)
        leaq    (%r14,%r9), %rax        # row (i+1, j)
        movq    %r14, %rbx
        subq    %r9, %rbx               # row (i-1, j)
        leaq    (%r14,%r8), %rcx        # row (i, j+1)
        movq    %r14, %rdx
        subq    %r8, %rdx               # row (i, j-1)
        movq    $8, %rbp                # rbp = byte offset of k=1 in the row
        cmpq    %r10, %rbp
        jae     .Ltail_s
        .p2align 4
.Lkvec_s:
        movupd  (%r14,%rbp), %xmm0      # c
        movapd  %xmm0, %xmm7
        addpd   %xmm7, %xmm7            # 2c
        movupd  (%rax,%rbp), %xmm1      # up
        subpd   %xmm7, %xmm1            # up - 2c
        movupd  (%rbx,%rbp), %xmm3      # dn
        addpd   %xmm3, %xmm1            # (up - 2c) + dn
        mulpd   %xmm2, %xmm1            # t1 = 0.125*(...)
        addpd   %xmm1, %xmm0            # c + t1
        movupd  (%rcx,%rbp), %xmm1      # jp
        subpd   %xmm7, %xmm1
        movupd  (%rdx,%rbp), %xmm3      # jm
        addpd   %xmm3, %xmm1
        mulpd   %xmm2, %xmm1            # t2
        addpd   %xmm1, %xmm0
        movupd  8(%r14,%rbp), %xmm1     # kp
        subpd   %xmm7, %xmm1
        movupd  -8(%r14,%rbp), %xmm3    # km
        addpd   %xmm3, %xmm1
        mulpd   %xmm2, %xmm1            # t3
        addpd   %xmm1, %xmm0
        movupd  %xmm0, (%r15,%rbp)
        addq    $16, %rbp
        cmpq    %r10, %rbp
        jb      .Lkvec_s
.Ltail_s:
        cmpq    %r11, %rbp
        jae     .Lkd_s
.Lksc_s:
        movsd   (%rax,%rbp), %xmm1      # up
        movsd   (%rbx,%rbp), %xmm3      # dn
        movsd   (%r14,%rbp), %xmm0      # c
        movsd   %xmm0, %xmm4
        addsd   %xmm4, %xmm4            # 2c
        subsd   %xmm4, %xmm1            # up - 2c
        addsd   %xmm3, %xmm1
        mulsd   .Lc_e(%rip), %xmm1      # t1
        addsd   %xmm1, %xmm0            # c + t1
        movsd   (%rcx,%rbp), %xmm1      # jp
        subsd   %xmm4, %xmm1
        movsd   (%rdx,%rbp), %xmm3      # jm
        addsd   %xmm3, %xmm1
        mulsd   .Lc_e(%rip), %xmm1      # t2
        addsd   %xmm1, %xmm0
        movsd   8(%r14,%rbp), %xmm1     # kp
        subsd   %xmm4, %xmm1
        movsd   -8(%r14,%rbp), %xmm3    # km
        addsd   %xmm3, %xmm1
        mulsd   .Lc_e(%rip), %xmm1      # t3
        addsd   %xmm1, %xmm0
        movsd   %xmm0, (%r15,%rbp)
        addq    $8, %rbp
        cmpq    %r11, %rbp
        jb      .Lksc_s
.Lkd_s:
        addq    %r8, %r14
        addq    %r8, %r15
        cmpq    %rsi, %r14
        jb      .Lj_s
        addq    %r9, %r12
        addq    %r9, %r13
        decq    %rdi
        jnz     .Li_s
        # swap source / destination for the next half-step
        movq    (%rsp), %rax
        movq    8(%rsp), %rcx
        movq    %rcx, (%rsp)
        movq    %rax, 8(%rsp)
        decq    16(%rsp)
        jnz     .Lploop_s
        jmp     .Lepi

# ======================== AVX path: 4 doubles / iter ========================
.Lploop_v:
        movq    (%rsp), %r12
        addq    %r9, %r12               # source plane i=1
        movq    8(%rsp), %r13
        addq    %r9, %r13               # dest   plane i=1
        movq    %r8, %rdi
        subq    $16, %rdi
        shrq    $3, %rdi                # rdi = n-2 (interior planes)
.Li_v:
        leaq    (%r12,%r9), %rsi
        subq    %r8, %rsi               # rsi = exclusive end of interior rows
        movq    %r12, %r14
        addq    %r8, %r14               # source row j=1
        movq    %r13, %r15
        addq    %r8, %r15               # dest   row j=1
.Lj_v:
        leaq    (%r14,%r9), %rax        # row (i+1, j)
        movq    %r14, %rbx
        subq    %r9, %rbx               # row (i-1, j)
        leaq    (%r14,%r8), %rcx        # row (i, j+1)
        movq    %r14, %rdx
        subq    %r8, %rdx               # row (i, j-1)
        movq    $8, %rbp                # rbp = byte offset of k=1 in the row
        cmpq    %r10, %rbp
        jae     .Ltail_v
        .p2align 4
.Lkvec_v:
        vmovupd (%r14,%rbp), %ymm0      # c
        vaddpd  %ymm0, %ymm0, %ymm7     # 2c
        vmovupd (%rax,%rbp), %ymm1      # up
        vsubpd  %ymm7, %ymm1, %ymm1     # up - 2c
        vmovupd (%rbx,%rbp), %ymm2      # dn
        vaddpd  %ymm2, %ymm1, %ymm1     # (up - 2c) + dn
        vmulpd  %ymm8, %ymm1, %ymm1     # t1 = 0.125*(...)
        vaddpd  %ymm1, %ymm0, %ymm0     # c + t1
        vmovupd (%rcx,%rbp), %ymm1      # jp
        vsubpd  %ymm7, %ymm1, %ymm1
        vmovupd (%rdx,%rbp), %ymm2      # jm
        vaddpd  %ymm2, %ymm1, %ymm1
        vmulpd  %ymm8, %ymm1, %ymm1     # t2
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%r14,%rbp), %ymm1     # kp
        vsubpd  %ymm7, %ymm1, %ymm1
        vmovupd -8(%r14,%rbp), %ymm2    # km
        vaddpd  %ymm2, %ymm1, %ymm1
        vmulpd  %ymm8, %ymm1, %ymm1     # t3
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r15,%rbp)
        addq    $32, %rbp
        cmpq    %r10, %rbp
        jb      .Lkvec_v
.Ltail_v:
        cmpq    %r11, %rbp
        jae     .Lkd_v
.Lksc_v:
        vmovsd  (%rax,%rbp), %xmm1      # up
        vmovsd  (%rbx,%rbp), %xmm3      # dn
        vmovsd  (%r14,%rbp), %xmm0      # c
        vaddsd  %xmm0, %xmm0, %xmm4     # 2c
        vsubsd  %xmm4, %xmm1, %xmm1     # up - 2c
        vaddsd  %xmm3, %xmm1, %xmm1
        vmulsd  .Lc_e(%rip), %xmm1, %xmm1       # t1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rcx,%rbp), %xmm1      # jp
        vsubsd  %xmm4, %xmm1, %xmm1
        vmovsd  (%rdx,%rbp), %xmm3      # jm
        vaddsd  %xmm3, %xmm1, %xmm1
        vmulsd  .Lc_e(%rip), %xmm1, %xmm1       # t2
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  8(%r14,%rbp), %xmm1     # kp
        vsubsd  %xmm4, %xmm1, %xmm1
        vmovsd  -8(%r14,%rbp), %xmm3    # km
        vaddsd  %xmm3, %xmm1, %xmm1
        vmulsd  .Lc_e(%rip), %xmm1, %xmm1       # t3
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r15,%rbp)
        addq    $8, %rbp
        cmpq    %r11, %rbp
        jb      .Lksc_v
.Lkd_v:
        addq    %r8, %r14
        addq    %r8, %r15
        cmpq    %rsi, %r14
        jb      .Lj_v
        addq    %r9, %r12
        addq    %r9, %r13
        decq    %rdi
        jnz     .Li_v
        movq    (%rsp), %rax
        movq    8(%rsp), %rcx
        movq    %rcx, (%rsp)
        movq    %rax, 8(%rsp)
        decq    16(%rsp)
        jnz     .Lploop_v
        vzeroupper

.Lepi:
        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .p2align 4
.Lc_e2: .double 0.125, 0.125
        .p2align 3
.Lc_e:  .double 0.125

        .section .note.GNU-stack,"",@progbits
