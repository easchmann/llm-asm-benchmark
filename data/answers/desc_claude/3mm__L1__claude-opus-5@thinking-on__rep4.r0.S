/* mm3: E = A*B ; F = C*D ; G = E*F   (row-major, doubles) */

    .text
    .globl mm3
    .type   mm3, @function

/* ---------------------------------------------------------------
   SysV args:
     rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
     stack:  A, B, F, C, D, G
   ---------------------------------------------------------------
   Stack frame (after 6 pushes + sub $208):
       0..143 : 3 GEMM descriptors { M, N, K, pA, pB, pC }
       144    : 3*ldb bytes
       152    : current descriptor pointer
       160    : pA + (M & ~3)*lda      (limit of 4-row blocks)
       168    : pA + M*lda             (end of A rows)
       176    : current panel end   (byte column offset)
       184    : next panel start    (byte column offset)
       192    : current panel start (byte column offset)
     264..304 : incoming stack arguments A,B,F,C,D,G

   GEMM body register use:
       r8=M  r9=N  r10=K  r11=pA  r12=pB  r13=pC
       rsi=lda(bytes) rdi=3*lda  rbp=ldb=ldc(bytes)
       r14=current A row ptr   r15=current C row ptr
       rbx=column byte offset  rax,rcx,rdx = scratch
   --------------------------------------------------------------- */

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $208, %rsp

    /* ---- descriptor 0 : E(ni x nj) = A(ni x nk) * B(nk x nj) ---- */
    movq    %rdi, 0(%rsp)            /* M = ni */
    movq    %rsi, 8(%rsp)            /* N = nj */
    movq    %rdx, 16(%rsp)           /* K = nk */
    movq    264(%rsp), %rax          /* A */
    movq    %rax, 24(%rsp)
    movq    272(%rsp), %rax          /* B */
    movq    %rax, 32(%rsp)
    movq    %r9, 40(%rsp)            /* out = E */

    /* ---- descriptor 1 : F(nj x nl) = C(nj x nm) * D(nm x nl) ---- */
    movq    %rsi, 48(%rsp)           /* M = nj */
    movq    %rcx, 56(%rsp)           /* N = nl */
    movq    %r8, 64(%rsp)            /* K = nm */
    movq    288(%rsp), %rax          /* C */
    movq    %rax, 72(%rsp)
    movq    296(%rsp), %rax          /* D */
    movq    %rax, 80(%rsp)
    movq    280(%rsp), %rax          /* F */
    movq    %rax, 88(%rsp)

    /* ---- descriptor 2 : G(ni x nl) = E(ni x nj) * F(nj x nl) ---- */
    movq    %rdi, 96(%rsp)           /* M = ni */
    movq    %rcx, 104(%rsp)          /* N = nl */
    movq    %rsi, 112(%rsp)          /* K = nj */
    movq    %r9, 120(%rsp)           /* E */
    movq    280(%rsp), %rax          /* F */
    movq    %rax, 128(%rsp)
    movq    304(%rsp), %rax          /* G */
    movq    %rax, 136(%rsp)

    movq    %rsp, %rax
    movq    %rax, 152(%rsp)

/* ===================== loop over the 3 GEMMs ===================== */
.Lgemm_loop:
    movq    152(%rsp), %rax
    movq    0(%rax), %r8             /* M  */
    movq    8(%rax), %r9             /* N  */
    movq    16(%rax), %r10           /* K  */
    movq    24(%rax), %r11           /* pA */
    movq    32(%rax), %r12           /* pB */
    movq    40(%rax), %r13           /* pC */

    movq    %r10, %rsi
    shlq    $3, %rsi                 /* lda  = K*8 */
    leaq    (%rsi,%rsi,2), %rdi      /* 3*lda */
    movq    %r9, %rbp
    shlq    $3, %rbp                 /* ldb  = ldc = N*8 */
    leaq    (%rbp,%rbp,2), %rax
    movq    %rax, 144(%rsp)          /* 3*ldb */

    movq    %r8, %rax
    andq    $-4, %rax
    imulq   %rsi, %rax
    addq    %r11, %rax
    movq    %rax, 160(%rsp)          /* 4-row block limit */
    movq    %r8, %rax
    imulq   %rsi, %rax
    addq    %r11, %rax
    movq    %rax, 168(%rsp)          /* A row end */

    movq    $0, 184(%rsp)            /* first panel starts at column 0 */

/* -------------------- loop over column panels -------------------- */
.Lpanel:
    movq    184(%rsp), %rax
    cmpq    %rbp, %rax
    jae     .Lgemm_done
    movq    %rax, 192(%rsp)          /* panel start */
    leaq    1024(%rax), %rdx         /* 128 columns per panel */
    cmpq    %rbp, %rdx
    jbe     .Lpanel_set
    movq    %rbp, %rdx
.Lpanel_set:
    movq    %rdx, 176(%rsp)          /* panel end */
    movq    %rdx, 184(%rsp)          /* next panel start */
    movq    %r11, %r14               /* A row ptr */
    movq    %r13, %r15               /* C row ptr */

/* ============ blocks of 4 rows ============ */
.Lrow4:
    cmpq    160(%rsp), %r14
    jae     .Lrow1
    movq    192(%rsp), %rbx

/* ---- 4 rows x 8 columns ---- */
.Lcol48:
    leaq    64(%rbx), %rax
    cmpq    176(%rsp), %rax
    ja      .Lcol44

    movq    %r14, %rax
    leaq    (%r12,%rbx), %rdx
    movq    %r10, %rcx
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    vxorpd  %xmm8, %xmm8, %xmm8
    vxorpd  %xmm9, %xmm9, %xmm9
    vxorpd  %xmm10, %xmm10, %xmm10
    vxorpd  %xmm11, %xmm11, %xmm11
.Lk48:
    vmovupd (%rdx), %ymm0
    vmovupd 32(%rdx), %ymm1
    vbroadcastsd (%rax), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm2, %ymm12
    vaddpd  %ymm12, %ymm5, %ymm5
    vbroadcastsd (%rax,%rsi), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm6, %ymm6
    vmulpd  %ymm1, %ymm2, %ymm12
    vaddpd  %ymm12, %ymm7, %ymm7
    vbroadcastsd (%rax,%rsi,2), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm8, %ymm8
    vmulpd  %ymm1, %ymm2, %ymm12
    vaddpd  %ymm12, %ymm9, %ymm9
    vbroadcastsd (%rax,%rdi), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm10, %ymm10
    vmulpd  %ymm1, %ymm2, %ymm12
    vaddpd  %ymm12, %ymm11, %ymm11
    addq    $8, %rax
    addq    %rbp, %rdx
    decq    %rcx
    jnz     .Lk48

    movq    144(%rsp), %rcx
    leaq    (%r15,%rbx), %rax
    vmovupd %ymm4, (%rax)
    vmovupd %ymm5, 32(%rax)
    vmovupd %ymm6, (%rax,%rbp)
    vmovupd %ymm7, 32(%rax,%rbp)
    vmovupd %ymm8, (%rax,%rbp,2)
    vmovupd %ymm9, 32(%rax,%rbp,2)
    vmovupd %ymm10, (%rax,%rcx)
    vmovupd %ymm11, 32(%rax,%rcx)

    addq    $64, %rbx
    jmp     .Lcol48

/* ---- 4 rows x 4 columns ---- */
.Lcol44:
    leaq    32(%rbx), %rax
    cmpq    176(%rsp), %rax
    ja      .Lcol41

    movq    %r14, %rax
    leaq    (%r12,%rbx), %rdx
    movq    %r10, %rcx
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
.Lk44:
    vmovupd (%rdx), %ymm0
    vbroadcastsd (%rax), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vbroadcastsd (%rax,%rsi), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5
    vbroadcastsd (%rax,%rsi,2), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm6, %ymm6
    vbroadcastsd (%rax,%rdi), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm7, %ymm7
    addq    $8, %rax
    addq    %rbp, %rdx
    decq    %rcx
    jnz     .Lk44

    movq    144(%rsp), %rcx
    leaq    (%r15,%rbx), %rax
    vmovupd %ymm4, (%rax)
    vmovupd %ymm5, (%rax,%rbp)
    vmovupd %ymm6, (%rax,%rbp,2)
    vmovupd %ymm7, (%rax,%rcx)

    addq    $32, %rbx
    jmp     .Lcol44

/* ---- 4 rows x 1 column ---- */
.Lcol41:
    cmpq    176(%rsp), %rbx
    jae     .Lrow4_adv

    movq    %r14, %rax
    leaq    (%r12,%rbx), %rdx
    movq    %r10, %rcx
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
.Lk41:
    vmovsd  (%rdx), %xmm0
    vmulsd  (%rax), %xmm0, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    vmulsd  (%rax,%rsi), %xmm0, %xmm1
    vaddsd  %xmm1, %xmm5, %xmm5
    vmulsd  (%rax,%rsi,2), %xmm0, %xmm1
    vaddsd  %xmm1, %xmm6, %xmm6
    vmulsd  (%rax,%rdi), %xmm0, %xmm1
    vaddsd  %xmm1, %xmm7, %xmm7
    addq    $8, %rax
    addq    %rbp, %rdx
    decq    %rcx
    jnz     .Lk41

    movq    144(%rsp), %rcx
    leaq    (%r15,%rbx), %rax
    vmovsd  %xmm4, (%rax)
    vmovsd  %xmm5, (%rax,%rbp)
    vmovsd  %xmm6, (%rax,%rbp,2)
    vmovsd  %xmm7, (%rax,%rcx)

    addq    $8, %rbx
    jmp     .Lcol41

.Lrow4_adv:
    addq    %rsi, %r14
    addq    %rdi, %r14               /* += 4*lda */
    addq    %rbp, %r15
    addq    144(%rsp), %r15          /* += 4*ldc */
    jmp     .Lrow4

/* ============ leftover single rows ============ */
.Lrow1:
    cmpq    168(%rsp), %r14
    jae     .Lpanel
    movq    192(%rsp), %rbx

/* ---- 1 row x 8 columns ---- */
.Lcol18:
    leaq    64(%rbx), %rax
    cmpq    176(%rsp), %rax
    ja      .Lcol14

    movq    %r14, %rax
    leaq    (%r12,%rbx), %rdx
    movq    %r10, %rcx
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm5, %xmm5, %xmm5
.Lk18:
    vbroadcastsd (%rax), %ymm2
    vmulpd  (%rdx), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmulpd  32(%rdx), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm5, %ymm5
    addq    $8, %rax
    addq    %rbp, %rdx
    decq    %rcx
    jnz     .Lk18

    leaq    (%r15,%rbx), %rax
    vmovupd %ymm4, (%rax)
    vmovupd %ymm5, 32(%rax)

    addq    $64, %rbx
    jmp     .Lcol18

/* ---- 1 row x 4 columns ---- */
.Lcol14:
    leaq    32(%rbx), %rax
    cmpq    176(%rsp), %rax
    ja      .Lcol11

    movq    %r14, %rax
    leaq    (%r12,%rbx), %rdx
    movq    %r10, %rcx
    vxorpd  %xmm4, %xmm4, %xmm4
.Lk14:
    vbroadcastsd (%rax), %ymm2
    vmulpd  (%rdx), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    addq    $8, %rax
    addq    %rbp, %rdx
    decq    %rcx
    jnz     .Lk14

    leaq    (%r15,%rbx), %rax
    vmovupd %ymm4, (%rax)

    addq    $32, %rbx
    jmp     .Lcol14

/* ---- 1 row x 1 column ---- */
.Lcol11:
    cmpq    176(%rsp), %rbx
    jae     .Lrow1_adv

    movq    %r14, %rax
    leaq    (%r12,%rbx), %rdx
    movq    %r10, %rcx
    vxorpd  %xmm4, %xmm4, %xmm4
.Lk11:
    vmovsd  (%rax), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    addq    $8, %rax
    addq    %rbp, %rdx
    decq    %rcx
    jnz     .Lk11

    leaq    (%r15,%rbx), %rax
    vmovsd  %xmm4, (%rax)

    addq    $8, %rbx
    jmp     .Lcol11

.Lrow1_adv:
    addq    %rsi, %r14
    addq    %rbp, %r15
    jmp     .Lrow1

/* ===================== next GEMM ===================== */
.Lgemm_done:
    movq    152(%rsp), %rax
    addq    $48, %rax
    movq    %rax, 152(%rsp)
    leaq    144(%rsp), %rdx
    cmpq    %rdx, %rax
    jb      .Lgemm_loop

    vzeroupper
    addq    $208, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
