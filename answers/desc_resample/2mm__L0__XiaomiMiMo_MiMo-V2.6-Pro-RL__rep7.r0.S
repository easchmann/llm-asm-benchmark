        .text
        .globl  mm2
        .type   mm2, @function

mm2:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $88, %rsp               # 16-byte aligned frame, locals below

        # ---- arguments -------------------------------------------------
        # rdi=ni  rsi=nj  rdx=nk  rcx=nl  xmm0=alpha  xmm1=beta
        # r8=tmp  r9=A    stack: B,C,D
        movq    %rdi, %r14              # ni
        movq    %rsi, %r13              # nj
        movq    %rdx, %r12              # nk
        movq    %rcx, %r15              # nl

        movq    %r8, -48(%rbp)          # tmp
        movq    %r9, -56(%rbp)          # A
        movq    16(%rbp), %rax          # B
        movq    %rax, -64(%rbp)
        movq    24(%rbp), %rax          # C
        movq    %rax, -72(%rbp)
        movq    32(%rbp), %rax          # D
        movq    %rax, -80(%rbp)

        vmovsd  %xmm0, %xmm14           # alpha (scalar)
        vbroadcastsd %xmm1, %ymm15      # beta  (vector); xmm15 also holds beta

        #=================================================================
        # Phase 1 :  tmp[i][j] = sum_k (alpha*A[i][k]) * B[k][j]
        #            computed exactly in k order (no FMA, identical
        #            rounding to the reference C code)
        #=================================================================
        xorq    %rbx, %rbx              # i = 0
.Li1:
        cmpq    %r14, %rbx
        jge     .Lphase2

        movq    %rbx, %rax
        imulq   %r12, %rax              # i*nk
        movq    -56(%rbp), %r9
        leaq    (%r9,%rax,8), %r9       # A_i

        movq    %rbx, %rax
        imulq   %r13, %rax              # i*nj
        movq    -48(%rbp), %r11
        leaq    (%r11,%rax,8), %r11     # tmp_i

        xorq    %rdx, %rdx              # j = 0

        # ---- j in blocks of 32 (8 ymm accumulators) -------------------
.Lj1_32:
        movq    %r13, %rax
        subq    %rdx, %rax              # remaining
        cmpq    $32, %rax
        jl      .Lj1_4

        movq    -64(%rbp), %rax
        leaq    (%rax,%rdx,8), %rsi     # B + i*0 + k*nj + j  (stream)
        movq    %r9, %rdi               # A_i (stream)
        movq    %r12, %rcx              # k counter
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
.Lk1_32:
        vmovsd  (%rdi), %xmm8
        vmulsd  %xmm14, %xmm8, %xmm8    # alpha * A[i][k]
        vbroadcastsd %xmm8, %ymm8

        vmulpd    (%rsi), %ymm8, %ymm9
        vaddpd    %ymm9, %ymm0, %ymm0
        vmulpd   32(%rsi), %ymm8, %ymm9
        vaddpd    %ymm9, %ymm1, %ymm1
        vmulpd   64(%rsi), %ymm8, %ymm9
        vaddpd    %ymm9, %ymm2, %ymm2
        vmulpd   96(%rsi), %ymm8, %ymm9
        vaddpd    %ymm9, %ymm3, %ymm3
        vmulpd  128(%rsi), %ymm8, %ymm9
        vaddpd    %ymm9, %ymm4, %ymm4
        vmulpd  160(%rsi), %ymm8, %ymm9
        vaddpd    %ymm9, %ymm5, %ymm5
        vmulpd  192(%rsi), %ymm8, %ymm9
        vaddpd    %ymm9, %ymm6, %ymm6
        vmulpd  224(%rsi), %ymm8, %ymm9
        vaddpd    %ymm9, %ymm7, %ymm7

        addq    $8, %rdi
        leaq    (%rsi,%r13,8), %rsi     # next row of B
        decq    %rcx
        jnz     .Lk1_32

        vmovupd %ymm0,   (%r11,%rdx,8)
        vmovupd %ymm1,  32(%r11,%rdx,8)
        vmovupd %ymm2,  64(%r11,%rdx,8)
        vmovupd %ymm3,  96(%r11,%rdx,8)
        vmovupd %ymm4, 128(%r11,%rdx,8)
        vmovupd %ymm5, 160(%r11,%rdx,8)
        vmovupd %ymm6, 192(%r11,%rdx,8)
        vmovupd %ymm7, 224(%r11,%rdx,8)
        addq    $32, %rdx
        jmp     .Lj1_32

        # ---- j in blocks of 4 -----------------------------------------
.Lj1_4:
        movq    %r13, %rax
        subq    %rdx, %rax
        cmpq    $4, %rax
        jl      .Lj1_tail

        movq    -64(%rbp), %rax
        leaq    (%rax,%rdx,8), %rsi
        movq    %r9, %rdi
        movq    %r12, %rcx
        vxorpd  %ymm0, %ymm0, %ymm0
.Lk1_4:
        vmovsd  (%rdi), %xmm8
        vmulsd  %xmm14, %xmm8, %xmm8
        vbroadcastsd %xmm8, %ymm8
        vmulpd  (%rsi), %ymm8, %ymm9
        vaddpd  %ymm9, %ymm0, %ymm0
        addq    $8, %rdi
        leaq    (%rsi,%r13,8), %rsi
        decq    %rcx
        jnz     .Lk1_4
        vmovupd %ymm0, (%r11,%rdx,8)
        addq    $4, %rdx
        jmp     .Lj1_4

        # ---- scalar tail (0..3 columns) --------------------------------
.Lj1_tail:
        movq    -64(%rbp), %r10         # B base
.Lj1_tail_j:
        cmpq    %r13, %rdx
        jge     .Lj1_row_done
        leaq    (%r10,%rdx,8), %rsi
        movq    %r9, %rdi
        movq    %r12, %rcx
        vxorpd  %xmm0, %xmm0, %xmm0
.Lj1_tail_k:
        vmovsd  (%rdi), %xmm1
        vmulsd  %xmm14, %xmm1, %xmm1    # alpha * A[i][k]
        vmulsd  (%rsi), %xmm1, %xmm2    # * B[k][j]
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %rdi
        leaq    (%rsi,%r13,8), %rsi
        decq    %rcx
        jnz     .Lj1_tail_k
        vmovsd  %xmm0, (%r11,%rdx,8)
        incq    %rdx
        jmp     .Lj1_tail_j

.Lj1_row_done:
        incq    %rbx
        jmp     .Li1

        #=================================================================
        # Phase 2 :  D[i][j] = D[i][j]*beta + sum_k tmp[i][k]*C[k][j]
        #=================================================================
.Lphase2:
        xorq    %rbx, %rbx              # i = 0
.Li2:
        cmpq    %r14, %rbx
        jge     .Ldone

        movq    %rbx, %rax
        imulq   %r13, %rax              # i*nj
        movq    -48(%rbp), %r11
        leaq    (%r11,%rax,8), %r11     # tmp_i

        movq    %rbx, %rax
        imulq   %r15, %rax              # i*nl
        movq    -80(%rbp), %r10
        leaq    (%r10,%rax,8), %r10     # D_i

        xorq    %rdx, %rdx              # j = 0

        # ---- j in blocks of 32 ---------------------------------------
.Lj2_32:
        movq    %r15, %rax
        subq    %rdx, %rax
        cmpq    $32, %rax
        jl      .Lj2_4

        vmovupd   (%r10,%rdx,8), %ymm0
        vmulpd    %ymm15, %ymm0, %ymm0
        vmovupd  32(%r10,%rdx,8), %ymm1
        vmulpd    %ymm15, %ymm1, %ymm1
        vmovupd  64(%r10,%rdx,8), %ymm2
        vmulpd    %ymm15, %ymm2, %ymm2
        vmovupd  96(%r10,%rdx,8), %ymm3
        vmulpd    %ymm15, %ymm3, %ymm3
        vmovupd 128(%r10,%rdx,8), %ymm4
        vmulpd    %ymm15, %ymm4, %ymm4
        vmovupd 160(%r10,%rdx,8), %ymm5
        vmulpd    %ymm15, %ymm5, %ymm5
        vmovupd 192(%r10,%rdx,8), %ymm6
        vmulpd    %ymm15, %ymm6, %ymm6
        vmovupd 224(%r10,%rdx,8), %ymm7
        vmulpd    %ymm15, %ymm7, %ymm7

        movq    -72(%rbp), %rax
        leaq    (%rax,%rdx,8), %rsi     # C + j   (stream)
        movq    %r11, %rcx              # tmp_i (stream)
        movq    %r13, %rdi              # k counter = nj
.Lk2_32:
        vbroadcastsd (%rcx), %ymm8
        vmulpd    (%rsi), %ymm8, %ymm9
        vaddpd    %ymm9, %ymm0, %ymm0
        vmulpd   32(%rsi), %ymm8, %ymm9
        vaddpd    %ymm9, %ymm1, %ymm1
        vmulpd   64(%rsi), %ymm8, %ymm9
        vaddpd    %ymm9, %ymm2, %ymm2
        vmulpd   96(%rsi), %ymm8, %ymm9
        vaddpd    %ymm9, %ymm3, %ymm3
        vmulpd  128(%rsi), %ymm8, %ymm9
        vaddpd    %ymm9, %ymm4, %ymm4
        vmulpd  160(%rsi), %ymm8, %ymm9
        vaddpd    %ymm9, %ymm5, %ymm5
        vmulpd  192(%rsi), %ymm8, %ymm9
        vaddpd    %ymm9, %ymm6, %ymm6
        vmulpd  224(%rsi), %ymm8, %ymm9
        vaddpd    %ymm9, %ymm7, %ymm7

        addq    $8, %rcx
        leaq    (%rsi,%r15,8), %rsi     # next row of C
        decq    %rdi
        jnz     .Lk2_32

        vmovupd %ymm0,   (%r10,%rdx,8)
        vmovupd %ymm1,  32(%r10,%rdx,8)
        vmovupd %ymm2,  64(%r10,%rdx,8)
        vmovupd %ymm3,  96(%r10,%rdx,8)
        vmovupd %ymm4, 128(%r10,%rdx,8)
        vmovupd %ymm5, 160(%r10,%rdx,8)
        vmovupd %ymm6, 192(%r10,%rdx,8)
        vmovupd %ymm7, 224(%r10,%rdx,8)
        addq    $32, %rdx
        jmp     .Lj2_32

        # ---- j in blocks of 4 -----------------------------------------
.Lj2_4:
        movq    %r15, %rax
        subq    %rdx, %rax
        cmpq    $4, %rax
        jl      .Lj2_tail

        vmovupd (%r10,%rdx,8), %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        movq    -72(%rbp), %rax
        leaq    (%rax,%rdx,8), %rsi
        movq    %r11, %rcx
        movq    %r13, %rdi
.Lk2_4:
        vbroadcastsd (%rcx), %ymm8
        vmulpd  (%rsi), %ymm8, %ymm9
        vaddpd  %ymm9, %ymm0, %ymm0
        addq    $8, %rcx
        leaq    (%rsi,%r15,8), %rsi
        decq    %rdi
        jnz     .Lk2_4
        vmovupd %ymm0, (%r10,%rdx,8)
        addq    $4, %rdx
        jmp     .Lj2_4

        # ---- scalar tail ----------------------------------------------
.Lj2_tail:
        movq    -72(%rbp), %r8          # C base
.Lj2_tail_j:
        cmpq    %r15, %rdx
        jge     .Li2_next
        vmovsd  (%r10,%rdx,8), %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0    # D[i][j] *= beta
        leaq    (%r8,%rdx,8), %rsi
        movq    %r11, %rcx
        movq    %r13, %rdi
.Lj2_tail_k:
        vmovsd  (%rcx), %xmm1           # tmp[i][k]
        vmulsd  (%rsi), %xmm1, %xmm2    # * C[k][j]
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %rcx
        leaq    (%rsi,%r15,8), %rsi
        decq    %rdi
        jnz     .Lj2_tail_k
        vmovsd  %xmm0, (%r10,%rdx,8)
        incq    %rdx
        jmp     .Lj2_tail_j

.Li2_next:
        incq    %rbx
        jmp     .Li2

        #=================================================================
.Ldone:
        vzeroupper
        addq    $88, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
