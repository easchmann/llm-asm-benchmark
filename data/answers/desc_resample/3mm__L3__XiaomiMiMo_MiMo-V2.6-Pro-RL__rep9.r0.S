#
#   mm3 -  G = (A * B) * (C * D)
#
#   All matrices are stored row major: element (i,j) of a matrix with c
#   columns lives at index i*c + j.
#
#       A : ni x nk      B : nk x nj      E = A*B  : ni x nj
#       C : nj x nm      D : nm x nl      F = C*D  : nj x nl
#       G = E*F          : ni x nl
#
#   E and F are used as scratch memory for the two inner products.
#
#   System V AMD64 calling convention:
#       rdi = ni,  rsi = nj,  rdx = nk,  rcx = nl,  r8 = nm,  r9 = E
#       [rsp+ 8] = A    [rsp+16] = B    [rsp+24] = F
#       [rsp+32] = C    [rsp+40] = D    [rsp+48] = G      (on entry)
#
#   Compute kernel (used three times):
#       P (nr x nc) = X (nr x nk) * Y (nk x nc)
#       for i: for k: a = X[i,k];  P[i,:] += a * Y[k,:]     (vectorised over j)
#

# --- local frame slots (offsets from %rsp after the prologue) -------------
        .set    S_NI,   0
        .set    S_NJ,   8
        .set    S_NK,  16
        .set    S_NL,  24
        .set    S_NM,  32
        .set    S_E,   40
        .set    S_A,   48
        .set    S_B,   56
        .set    S_F,   64
        .set    S_C,   72
        .set    S_D,   80
        .set    S_G,   88

# --- caller's stack arguments (offsets from %rsp after the prologue) ------
        .set    P_A,  160
        .set    P_B,  168
        .set    P_F,  176
        .set    P_C,  184
        .set    P_D,  192
        .set    P_G,  200

        .text
        .p2align 4
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $104, %rsp              # 13 slots, keeps %rsp 16-byte aligned

        # save the parameters (registers are free to be reused afterwards)
        movq    %rdi,    S_NI(%rsp)
        movq    %rsi,    S_NJ(%rsp)
        movq    %rdx,    S_NK(%rsp)
        movq    %rcx,    S_NL(%rsp)
        movq    %r8,     S_NM(%rsp)
        movq    %r9,     S_E(%rsp)
        movq    P_A(%rsp), %rax
        movq    %rax,    S_A(%rsp)
        movq    P_B(%rsp), %rax
        movq    %rax,    S_B(%rsp)
        movq    P_F(%rsp), %rax
        movq    %rax,    S_F(%rsp)
        movq    P_C(%rsp), %rax
        movq    %rax,    S_C(%rsp)
        movq    P_D(%rsp), %rax
        movq    %rax,    S_D(%rsp)
        movq    P_G(%rsp), %rax
        movq    %rax,    S_G(%rsp)

#==========================================================================
#   E = A * B         (ni x nk) * (nk x nj)  ->  ni x nj
#   nr = ni,  nk = nk,  nc = nj,  X = A,  Y = B,  P = E
#==========================================================================

        # -------- clear P (nr*nc doubles) --------
        movq    S_E(%rsp), %rdi
        movq    S_NI(%rsp), %rax
        imulq   S_NJ(%rsp), %rax                # rax = nr*nc
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rax, %rcx
        andq    $3, %rax                        # scalar remainder count
        shrq    $2, %rcx                        # ymm block count
        jz      .Lzrem1
.Lzvec1:
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        decq    %rcx
        jnz     .Lzvec1
.Lzrem1:
        testq   %rax, %rax
        jz      .Lzend1
.Lzsca1:
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jnz     .Lzsca1
.Lzend1:

        # -------- accumulate: P[i,j] += X[i,k]*Y[k,j] --------
        movq    S_NI(%rsp), %rbx                # i counter (nr)
        movq    S_NJ(%rsp), %r13                # nc
        leaq    (,%r13,8), %rbp                 # bytes per row
        movq    S_E(%rsp), %r15                 # pointer to row of P
        movq    S_A(%rsp), %r14                 # pointer into X
.Li1:
        testq   %rbx, %rbx
        jz      .Lie1
        movq    S_NK(%rsp), %r12                # k counter (nk)
        movq    S_B(%rsp), %r10                 # pointer to row of Y
.Lk1:
        testq   %r12, %r12
        jz      .Lke1

        vbroadcastsd (%r14), %ymm1              # a = X[i,k]

        movq    %r15, %rsi                      # p = &P[i,0]
        movq    %r10, %rdx                      # y = &Y[k,0]
        movq    %r13, %rcx
        movq    %rcx, %rax
        andq    $3, %rax                        # scalar tail count
        shrq    $2, %rcx                        # ymm count
        jz      .Lssa1

        movq    %rcx, %r11
        andq    $1, %r11                        # single ymm left over?
        shrq    $1, %rcx                        # pairs of ymm
        jz      .Lv11
.Lv21:
        vmovupd (%rdx), %ymm2
        vmovupd 32(%rdx), %ymm3
        vmulpd  %ymm2, %ymm1, %ymm2
        vmulpd  %ymm3, %ymm1, %ymm3
        vaddpd  %ymm2, (%rsi), %ymm2
        vaddpd  %ymm3, 32(%rsi), %ymm3
        vmovupd %ymm2, (%rsi)
        vmovupd %ymm3, 32(%rsi)
        addq    $64, %rsi
        addq    $64, %rdx
        decq    %rcx
        jnz     .Lv21
        testq   %r11, %r11
        jz      .Lssa1
.Lv11:
        vmovupd (%rdx), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm2
        vaddpd  %ymm2, (%rsi), %ymm2
        vmovupd %ymm2, (%rsi)
        addq    $32, %rsi
        addq    $32, %rdx
.Lssa1:
        testq   %rax, %rax
        jz      .Lkn1
.Lsca1:
        vmovsd  (%rdx), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm2
        vaddsd  %xmm2, (%rsi), %xmm2
        vmovsd  %xmm2, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rax
        jnz     .Lsca1
.Lkn1:
        addq    $8, %r14                        # next element of X row
        addq    %rbp, %r10                      # next row of Y
        decq    %r12
        jnz     .Lk1
.Lke1:
        addq    %rbp, %r15                      # next row of P
        decq    %rbx
        jnz     .Li1
.Lie1:

#==========================================================================
#   F = C * D         (nj x nm) * (nm x nl)  ->  nj x nl
#   nr = nj,  nk = nm,  nc = nl,  X = C,  Y = D,  P = F
#==========================================================================

        # -------- clear P (nr*nc doubles) --------
        movq    S_F(%rsp), %rdi
        movq    S_NJ(%rsp), %rax
        imulq   S_NL(%rsp), %rax                # rax = nr*nc
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rax, %rcx
        andq    $3, %rax
        shrq    $2, %rcx
        jz      .Lzrem2
.Lzvec2:
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        decq    %rcx
        jnz     .Lzvec2
.Lzrem2:
        testq   %rax, %rax
        jz      .Lzend2
.Lzsca2:
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jnz     .Lzsca2
.Lzend2:

        # -------- accumulate: P[i,j] += X[i,k]*Y[k,j] --------
        movq    S_NJ(%rsp), %rbx                # i counter (nr)
        movq    S_NL(%rsp), %r13                # nc
        leaq    (,%r13,8), %rbp
        movq    S_F(%rsp), %r15
        movq    S_C(%rsp), %r14
.Li2:
        testq   %rbx, %rbx
        jz      .Lie2
        movq    S_NM(%rsp), %r12                # k counter (nk)
        movq    S_D(%rsp), %r10
.Lk2:
        testq   %r12, %r12
        jz      .Lke2

        vbroadcastsd (%r14), %ymm1

        movq    %r15, %rsi
        movq    %r10, %rdx
        movq    %r13, %rcx
        movq    %rcx, %rax
        andq    $3, %rax
        shrq    $2, %rcx
        jz      .Lssa2

        movq    %rcx, %r11
        andq    $1, %r11
        shrq    $1, %rcx
        jz      .Lv12
.Lv22:
        vmovupd (%rdx), %ymm2
        vmovupd 32(%rdx), %ymm3
        vmulpd  %ymm2, %ymm1, %ymm2
        vmulpd  %ymm3, %ymm1, %ymm3
        vaddpd  %ymm2, (%rsi), %ymm2
        vaddpd  %ymm3, 32(%rsi), %ymm3
        vmovupd %ymm2, (%rsi)
        vmovupd %ymm3, 32(%rsi)
        addq    $64, %rsi
        addq    $64, %rdx
        decq    %rcx
        jnz     .Lv22
        testq   %r11, %r11
        jz      .Lssa2
.Lv12:
        vmovupd (%rdx), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm2
        vaddpd  %ymm2, (%rsi), %ymm2
        vmovupd %ymm2, (%rsi)
        addq    $32, %rsi
        addq    $32, %rdx
.Lssa2:
        testq   %rax, %rax
        jz      .Lkn2
.Lsca2:
        vmovsd  (%rdx), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm2
        vaddsd  %xmm2, (%rsi), %xmm2
        vmovsd  %xmm2, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rax
        jnz     .Lsca2
.Lkn2:
        addq    $8, %r14
        addq    %rbp, %r10
        decq    %r12
        jnz     .Lk2
.Lke2:
        addq    %rbp, %r15
        decq    %rbx
        jnz     .Li2
.Lie2:

#==========================================================================
#   G = E * F         (ni x nj) * (nj x nl)  ->  ni x nl
#   nr = ni,  nk = nj,  nc = nl,  X = E,  Y = F,  P = G
#==========================================================================

        # -------- clear P (nr*nc doubles) --------
        movq    S_G(%rsp), %rdi
        movq    S_NI(%rsp), %rax
        imulq   S_NL(%rsp), %rax                # rax = nr*nc
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rax, %rcx
        andq    $3, %rax
        shrq    $2, %rcx
        jz      .Lzrem3
.Lzvec3:
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        decq    %rcx
        jnz     .Lzvec3
.Lzrem3:
        testq   %rax, %rax
        jz      .Lzend3
.Lzsca3:
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jnz     .Lzsca3
.Lzend3:

        # -------- accumulate: P[i,j] += X[i,k]*Y[k,j] --------
        movq    S_NI(%rsp), %rbx                # i counter (nr)
        movq    S_NL(%rsp), %r13                # nc
        leaq    (,%r13,8), %rbp
        movq    S_G(%rsp), %r15
        movq    S_E(%rsp), %r14
.Li3:
        testq   %rbx, %rbx
        jz      .Lie3
        movq    S_NJ(%rsp), %r12                # k counter (nk)
        movq    S_F(%rsp), %r10
.Lk3:
        testq   %r12, %r12
        jz      .Lke3

        vbroadcastsd (%r14), %ymm1

        movq    %r15, %rsi
        movq    %r10, %rdx
        movq    %r13, %rcx
        movq    %rcx, %rax
        andq    $3, %rax
        shrq    $2, %rcx
        jz      .Lssa3

        movq    %rcx, %r11
        andq    $1, %r11
        shrq    $1, %rcx
        jz      .Lv13
.Lv23:
        vmovupd (%rdx), %ymm2
        vmovupd 32(%rdx), %ymm3
        vmulpd  %ymm2, %ymm1, %ymm2
        vmulpd  %ymm3, %ymm1, %ymm3
        vaddpd  %ymm2, (%rsi), %ymm2
        vaddpd  %ymm3, 32(%rsi), %ymm3
        vmovupd %ymm2, (%rsi)
        vmovupd %ymm3, 32(%rsi)
        addq    $64, %rsi
        addq    $64, %rdx
        decq    %rcx
        jnz     .Lv23
        testq   %r11, %r11
        jz      .Lssa3
.Lv13:
        vmovupd (%rdx), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm2
        vaddpd  %ymm2, (%rsi), %ymm2
        vmovupd %ymm2, (%rsi)
        addq    $32, %rsi
        addq    $32, %rdx
.Lssa3:
        testq   %rax, %rax
        jz      .Lkn3
.Lsca3:
        vmovsd  (%rdx), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm2
        vaddsd  %xmm2, (%rsi), %xmm2
        vmovsd  %xmm2, (%rsi)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rax
        jnz     .Lsca3
.Lkn3:
        addq    $8, %r14
        addq    %rbp, %r10
        decq    %r12
        jnz     .Lk3
.Lke3:
        addq    %rbp, %r15
        decq    %rbx
        jnz     .Li3
.Lie3:

        vzeroupper
        addq    $104, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
