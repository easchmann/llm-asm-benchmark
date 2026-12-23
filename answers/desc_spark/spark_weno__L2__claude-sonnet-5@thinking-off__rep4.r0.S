/* call-id: 054000 */
.text
.globl spark_weno
.type spark_weno,@function

/*
void spark_weno(long n, const double *q, const double *flat,
                 double smalldens, double smallpres,
                 double *qm, double *qp)

Args (SysV):
  rdi = n
  rsi = q
  rdx = flat
  xmm0 = smalldens
  xmm1 = smallpres
  rcx = qm
  r8  = qp
*/

spark_weno:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    /* save smalldens/smallpres on stack (we need registers for many xmms, but they're only used at the end) */
    sub     $32, %rsp
    movsd   %xmm0, 0(%rsp)   /* smalldens */
    movsd   %xmm1, 8(%rsp)   /* smallpres */

    /* rdi = n, rsi = q, rdx = flat, rcx = qm, r8 = qp */
    xorq    %r9, %r9          /* i = 0 */

    /* constants we will load via movsd from immediates stored in .rodata */
.Lloop:
    cmpq    %rdi, %r9
    jge     .Lpostloop

    /* compute pointer to cell i's q (index i+2): q + 7*(i+2)*8 */
    movq    %r9, %r10
    addq    $2, %r10
    imulq   $56, %r10, %r11   /* byte offset of cell i */
    addq    %rsi, %r11        /* r11 = &q[i] base (cell i, var0) */

    /* pointers to neighbor cells: im2, im1, i, ip1, ip2 */
    movq    %r11, %r12
    subq    $112, %r12        /* cell i-2 */
    movq    %r11, %r13
    subq    $56, %r13         /* cell i-1 */
    /* r11 = cell i */
    movq    %r11, %r14
    addq    $56, %r14         /* cell i+1 */
    movq    %r11, %r15
    addq    $112, %r15        /* cell i+2 */

    /* load flat[i] */
    movq    %r9, %rbx
    imulq   $8, %rbx, %rax
    addq    %rdx, %rax
    movsd   (%rax), %xmm15    /* xmm15 = f */

    /* compute 1-f into xmm14 */
    movsd   .Lone(%rip), %xmm14
    subsd   %xmm15, %xmm14    /* xmm14 = 1-f */

    /* loop over 7 variables */
    xorq    %rbp, %rbp        /* var index v = 0 */

.Lvarloop:
    cmpq    $7, %rbp
    jge     .Lvardone

    movq    %rbp, %rax
    leaq    (%r12,%rax,8), %rax
    movsd   (%rax), %xmm0     /* qm2 */
    leaq    (%r13,%rbp,8), %rax
    movsd   (%rax), %xmm1     /* qm1 */
    leaq    (%r11,%rbp,8), %rax
    movsd   (%rax), %xmm2     /* q0 */
    leaq    (%r14,%rbp,8), %rax
    movsd   (%rax), %xmm3     /* qp1 */
    leaq    (%r15,%rbp,8), %rax
    movsd   (%rax), %xmm4     /* qp2 */

    /* ---- compute P1,P2,P3 (right face candidates) ---- */
    /* P1 = 1/3*qm2 - 7/6*qm1 + 11/6*q0 */
    movsd   .Lc_1_3(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   .Lc_7_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   .Lc_11_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5      /* xmm5 = P1 */

    /* P2 = -1/6*qm1 + 5/6*q0 + 1/3*qp1 */
    movsd   .Lc_1_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   .Lc_5_6(%rip), %xmm7
    mulsd   %xmm2, %xmm7
    subsd   %xmm6, %xmm7
    movsd   .Lc_1_3(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm7      /* xmm7 = P2 */

    /* P3 = 1/3*q0 + 5/6*qp1 - 1/6*qp2 */
    movsd   .Lc_1_3(%rip), %xmm8
    mulsd   %xmm2, %xmm8
    movsd   .Lc_5_6(%rip), %xmm9
    mulsd   %xmm3, %xmm9
    addsd   %xmm9, %xmm8
    movsd   .Lc_1_6(%rip), %xmm9
    mulsd   %xmm4, %xmm9
    subsd   %xmm9, %xmm8      /* xmm8 = P3 */

    /* ---- compute M1,M2,M3 (left face candidates) ---- */
    /* M1 = -1/6*qm2 + 5/6*qm1 + 1/3*q0 */
    movsd   .Lc_1_6(%rip), %xmm9
    mulsd   %xmm0, %xmm9
    movsd   .Lc_5_6(%rip), %xmm10
    mulsd   %xmm1, %xmm10
    subsd   %xmm9, %xmm10
    movsd   .Lc_1_3(%rip), %xmm9
    mulsd   %xmm2, %xmm9
    addsd   %xmm9, %xmm10     /* xmm10 = M1 */

    /* M2 = 1/3*qm1 + 5/6*q0 - 1/6*qp1 */
    movsd   .Lc_1_3(%rip), %xmm9
    mulsd   %xmm1, %xmm9
    movsd   .Lc_5_6(%rip), %xmm11
    mulsd   %xmm2, %xmm11
    addsd   %xmm11, %xmm9
    movsd   .Lc_1_6(%rip), %xmm11
    mulsd   %xmm3, %xmm11
    subsd   %xmm11, %xmm9     /* xmm9 = M2 */

    /* M3 = 11/6*q0 - 7/6*qp1 + 1/3*qp2 */
    movsd   .Lc_11_6(%rip), %xmm11
    mulsd   %xmm2, %xmm11
    movsd   .Lc_7_6(%rip), %xmm12
    mulsd   %xmm3, %xmm12
    subsd   %xmm12, %xmm11
    movsd   .Lc_1_3(%rip), %xmm12
    mulsd   %xmm4, %xmm12
    addsd   %xmm12, %xmm11    /* xmm11 = M3 */

    /* save P1,P2,P3,M1,M2,M3 to stack since we need more scratch */
    sub     $96, %rsp
    movsd   %xmm5, 0(%rsp)   /* P1 */
    movsd   %xmm7, 8(%rsp)   /* P2 */
    movsd   %xmm8, 16(%rsp)  /* P3 */
    movsd   %xmm10, 24(%rsp) /* M1 */
    movsd   %xmm9, 32(%rsp)  /* M2 */
    movsd   %xmm11, 40(%rsp) /* M3 */
    movsd   %xmm0, 48(%rsp)  /* qm2 */
    movsd   %xmm1, 56(%rsp)  /* qm1 */
    movsd   %xmm2, 64(%rsp)  /* q0 */
    movsd   %xmm3, 72(%rsp)  /* qp1 */
    movsd   %xmm4, 80(%rsp)  /* qp2 */

    /* ---- beta1 = 13/12*(qm2-2*qm1+q0)^2 + 1/4*(qm2-4*qm1+3*q0)^2 ---- */
    movsd   48(%rsp), %xmm0  /* qm2 */
    movsd   56(%rsp), %xmm1  /* qm1 */
    movsd   64(%rsp), %xmm2  /* q0 */

    movsd   %xmm1, %xmm3
    mulsd   .Ltwo(%rip), %xmm3
    movsd   %xmm0, %xmm4
    subsd   %xmm3, %xmm4
    addsd   %xmm2, %xmm4      /* a = qm2-2*qm1+q0 */
    mulsd   %xmm4, %xmm4      /* a^2 */
    mulsd   .Lc_13_12(%rip), %xmm4  /* 13/12*a^2 */

    movsd   %xmm1, %xmm5
    mulsd   .Lfour(%rip), %xmm5
    movsd   %xmm0, %xmm6
    subsd   %xmm5, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .Lthree(%rip), %xmm7
    addsd   %xmm7, %xmm6      /* b = qm2-4*qm1+3*q0 */
    mulsd   %xmm6, %xmm6
    mulsd   .Lquarter(%rip), %xmm6

    addsd   %xmm6, %xmm4      /* xmm4 = beta1 */
    movsd   %xmm4, 88-0(%rsp) /* placeholder not used; keep in reg instead */

    /* keep beta1 in xmm13 */
    movsd   %xmm4, %xmm13

    /* ---- beta2 = 13/12*(qm1-2*q0+qp1)^2 + 1/4*(qm1-qp1)^2 ---- */
    movsd   56(%rsp), %xmm1  /* qm1 */
    movsd   64(%rsp), %xmm2  /* q0 */
    movsd   72(%rsp), %xmm3  /* qp1 */

    movsd   %xmm2, %xmm4
    mulsd   .Ltwo(%rip), %xmm4
    movsd   %xmm1, %xmm5
    subsd   %xmm4, %xmm5
    addsd   %xmm3, %xmm5      /* c = qm1-2*q0+qp1 */
    mulsd   %xmm5, %xmm5
    mulsd   .Lc_13_12(%rip), %xmm5

    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6      /* d = qm1-qp1 */
    mulsd   %xmm6, %xmm6
    mulsd   .Lquarter(%rip), %xmm6

    addsd   %xmm6, %xmm5      /* xmm5 = beta2 */

    /* ---- beta3 = 13/12*(q0-2*qp1+qp2)^2 + 1/4*(3*q0-4*qp1+qp2)^2 ---- */
    movsd   64(%rsp), %xmm2  /* q0 */
    movsd   72(%rsp), %xmm3  /* qp1 */
    movsd   80(%rsp), %xmm0  /* qp2 */

    movsd   %xmm3, %xmm6
    mulsd   .Ltwo(%rip), %xmm6
    movsd   %xmm2, %xmm7
    subsd   %xmm6, %xmm7
    addsd   %xmm0, %xmm7      /* e = q0-2*qp1+qp2 */
    mulsd   %xmm7, %xmm7
    mulsd   .Lc_13_12(%rip), %xmm7

    movsd   %xmm2, %xmm8
    mulsd   .Lthree(%rip), %xmm8
    movsd   %xmm3, %xmm9
    mulsd   .Lfour(%rip), %xmm9
    subsd   %xmm9, %xmm8
    addsd   %xmm0, %xmm8      /* f = 3*q0-4*qp1+qp2 */
    mulsd   %xmm8, %xmm8
    mulsd   .Lquarter(%rip), %xmm8

    addsd   %xmm8, %xmm7      /* xmm7 = beta3 */

    /* tau5 = |beta1 - beta3| */
    movsd   %xmm13, %xmm9
    subsd   %xmm7, %xmm9
    movsd   .Labsmask(%rip), %xmm10
    andpd   %xmm10, %xmm9     /* xmm9 = tau5 */

    /* save beta1,beta2,beta3,tau5 */
    movsd   %xmm13, 0(%rsp)   /* reuse slot: beta1 (overwrite P1, no longer needed... but we need P1 later!) */
    /* We must not clobber P-M values. Use extra stack space instead. */
    sub     $64, %rsp
    movsd   %xmm13, 0(%rsp)   /* beta1 */
    movsd   %xmm5, 8(%rsp)    /* beta2 */
    movsd   %xmm7, 16(%rsp)   /* beta3 */
    movsd   %xmm9, 24(%rsp)   /* tau5 */

    /* eps */
    movsd   .Leps(%rip), %xmm11

    /* alpha+_k = gammaP_k*(1+tau5/(beta_k+eps)) */
    /* beta1+eps */
    movsd   0(%rsp), %xmm0
    addsd   %xmm11, %xmm0
    movsd   24(%rsp), %xmm1
    movsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    addsd   .Lone(%rip), %xmm2
    mulsd   .Lgp1(%rip), %xmm2  /* alphaP1 */
    movsd   %xmm2, 32(%rsp)

    movsd   8(%rsp), %xmm0
    addsd   %xmm11, %xmm0
    movsd   24(%rsp), %xmm1
    movsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    addsd   .Lone(%rip), %xmm2
    mulsd   .Lgp2(%rip), %xmm2  /* alphaP2 */
    movsd   %xmm2, 40(%rsp)

    movsd   16(%rsp), %xmm0
    addsd   %xmm11, %xmm0
    movsd   24(%rsp), %xmm1
    movsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    addsd   .Lone(%rip), %xmm2
    mulsd   .Lgp3(%rip), %xmm2  /* alphaP3 */
    movsd   %xmm2, 48(%rsp)

    /* sum alphaP */
    movsd   32(%rsp), %xmm0
    addsd   40(%rsp), %xmm0
    addsd   48(%rsp), %xmm0   /* sumP */
    movsd   %xmm0, 56(%rsp)

    /* alpha-_k = gammaM_k*(1+tau5/(beta_k+eps)) */
    sub     $32, %rsp
    movsd   0+64(%rsp), %xmm0 /* beta1 (now at offset 0+64 after sub) */
    addsd   %xmm11, %xmm0
    movsd   24+64(%rsp), %xmm1
    movsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    addsd   .Lone(%rip), %xmm2
    mulsd   .Lgm1(%rip), %xmm2  /* alphaM1 */
    movsd   %xmm2, 0(%rsp)

    movsd   8+64(%rsp), %xmm0
    addsd   %xmm11, %xmm0
    movsd   24+64(%rsp), %xmm1
    movsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    addsd   .Lone(%rip), %xmm2
    mulsd   .Lgm2(%rip), %xmm2  /* alphaM2 */
    movsd   %xmm2, 8(%rsp)

    movsd   16+64(%rsp), %xmm0
    addsd   %xmm11, %xmm0
    movsd   24+64(%rsp), %xmm1
    movsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    addsd   .Lone(%rip), %xmm2
    mulsd   .Lgm3(%rip), %xmm2  /* alphaM3 */
    movsd   %xmm2, 16(%rsp)

    movsd   0(%rsp), %xmm0
    addsd   8(%rsp), %xmm0
    addsd   16(%rsp), %xmm0  /* sumM */
    movsd   %xmm0, 24(%rsp)

    /* now compute omegaP_k = alphaP_k/sumP, omegaM_k = alphaM_k/sumM */
    /* stack layout now (offset from current rsp):
       alphaM1=0, alphaM2=8, alphaM3=16, sumM=24
       alphaP1=32+64=96?, need to recompute offsets.
    */
    /* Let's just load with correct offsets:
       current rsp is base; above we pushed 64 then 32 => total extra 96 from the point
       right before "sub $64,%rsp". Let's recompute carefully using absolute offsets
       from the point right after "sub $96,%rsp" (the big P/M/q block). */

    /* offsets from current rsp:
       0: alphaM1
       8: alphaM2
       16: alphaM3
       24: sumM
       32(+64=96 orig): beta1       -> at current rsp+64+0
       40: beta2 -> rsp+64+8
       48: beta3 -> rsp+64+16
       56: tau5  -> rsp+64+24
       64: alphaP1 -> rsp+64+32
       72: alphaP2 -> rsp+64+40
       80: alphaP3 -> rsp+64+48
       88: sumP   -> rsp+64+56
       Then the original 96-byte block (P1..qp2) is at rsp+64+64 = rsp+128
    */

    movsd   64+32(%rsp), %xmm1  /* alphaP1 */
    movsd   64+56(%rsp), %xmm2  /* sumP */
    divsd   %xmm2, %xmm1         /* omegaP1 */
    movsd   128+0(%rsp), %xmm3   /* P1 */
    mulsd   %xmm3, %xmm1          /* omegaP1*P1 */
    movsd   %xmm1, %xmm14_SAVE_UNUSED
    /* accumulate uplus */
    movsd   %xmm1, %xmm12          /* uplus accum */

    movsd   64+40(%rsp), %xmm1  /* alphaP2 */
    divsd   64+56(%rsp), %xmm1 /* invalid: divsd needs reg or mem second operand ok actually divsd src can be mem */
    movsd   128+8(%rsp), %xmm3   /* P2 */
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm12

    movsd   64+48(%rsp), %xmm1  /* alphaP3 */
    divsd   64+56(%rsp), %xmm1
    movsd   128+16(%rsp), %xmm3  /* P3 */
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm12          /* xmm12 = sum omegaP_k*P_k */

    movsd   0(%rsp), %xmm1  /* alphaM1 */
    divsd   24(%rsp), %xmm1
    movsd   128+24(%rsp), %xmm3  /* M1 */
    mulsd   %xmm3, %xmm1
    movsd   %xmm1, %xmm0            /* uminus accum (use xmm0 since free) */

    movsd   8(%rsp), %xmm1  /* alphaM2 */
    divsd   24(%rsp), %xmm1
    movsd   128+32(%rsp), %xmm3  /* M2 */
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0

    movsd   16(%rsp), %xmm1  /* alphaM3 */
    divsd   24(%rsp), %xmm1
    movsd   128+40(%rsp), %xmm3  /* M3 */
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm0            /* xmm0 = sum omegaM_k*M_k */

    /* reload q0, f, 1-f */
    movsd   128+64(%rsp), %xmm2   /* q0 */

    /* uplus = f*sumP_term + (1-f)*q0 */
    mulsd   %xmm15, %xmm12          /* f * sumP_term */
    movsd   %xmm2, %xmm3
    mulsd   %xmm14, %xmm3           /* (1-f)*q0 */
    addsd   %xmm3, %xmm12            /* xmm12 = uplus */

    /* uminus = f*sumM_term + (1-f)*q0 */
    mulsd   %xmm15, %xmm0
    movsd   %xmm2, %xmm3
    mulsd   %xmm14, %xmm3
    addsd   %xmm3, %xmm0             /* xmm0 = uminus */

    /* monotonicity check: (uplus-q0)*(q0-uminus) <= 0 -> uplus=uminus=q0 */
    movsd   %xmm12, %xmm4
    subsd   %xmm2, %xmm4             /* uplus - q0 */
    movsd   %xmm2, %xmm5
    subsd   %xmm0, %xmm5             /* q0 - uminus */
    mulsd   %xmm5, %xmm4              /* product */
    xorpd   %xmm6, %xmm6
    comisd  %xmm6, %xmm4
    ja      .Lkeepvals     /* product > 0 => keep */
    /* else set both to q0 */
    movsd   %xmm2, %xmm12
    movsd   %xmm2, %xmm0
.Lkeepvals:

    /* restore stack: pop the 32+64+96 = 192 bytes we pushed for this var */
    add     $192, %rsp

    /* store results: qp[i] gets uplus (xmm12), qm[i] gets uminus (xmm0) */
    movq    %r9, %rax
    imulq   $56, %rax, %rax
    movq    %rcx, %r10        /* qm base */
    addq    %rax, %r10
    movq    %r8, %r11b2       /* placeholder, fix below */

    /* compute qm addr */
    movq    %rcx, %rax
    movq    %r9, %rbx
    imulq   $56, %rbx, %rbx
    addq    %rbx, %rax
    leaq    (%rax,%rbp,8), %rax
    movsd   %xmm0, (%rax)     /* qm[i][v] = uminus */

    movq    %r8, %rax
    addq    %rbx, %rax
    leaq    (%rax,%rbp,8), %rax
    movsd   %xmm12, (%rax)    /* qp[i][v] = uplus */

    incq    %rbp
    jmp     .Lvarloop

.Lvardone:
    incq    %r9
    jmp     .Lloop

.Lpostloop:
    /* clamp qm,qp rho(var0) and p(var4) with smalldens/smallpres */
    movsd   0(%rsp), %xmm0    /* smalldens, but rsp has changed due to earlier pushes? */
    /* Note: at this point in the function, rsp should be back to the state
       right after our initial "sub $32,%rsp" for smalldens/smallpres storage,
       since all per-variable pushes were balanced. */
    movsd   0(%rsp), %xmm0    /* smalldens */
    movsd   8(%rsp), %xmm1    /* smallpres */

    xorq    %r9, %r9
.Lclamp:
    cmpq    %rdi, %r9
    jge     .Lclampdone

    movq    %r9, %rax
    imulq   $56, %rax, %rax

    /* qm rho */
    movq    %rcx, %r10
    addq    %rax, %r10
    movsd   (%r10), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, (%r10)

    /* qm p (offset 4*8=32) */
    movsd   32(%r10), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%r10)

    /* qp rho */
    movq    %r8, %r11
    addq    %rax, %r11
    movsd   (%r11), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, (%r11)

    /* qp p */
    movsd   32(%r11), %xmm2
    maxsd   %xmm1, %xmm2
    movsd   %xmm2, 32(%r11)

    incq    %r9
    jmp     .Lclamp

.Lclampdone:
    add     $32, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size spark_weno, .-spark_weno

.section .rodata
.align 8
.Lone:      .double 1.0
.Ltwo:      .double 2.0
.Lthree:    .double 3.0
.Lfour:     .double 4.0
.Lquarter:  .double 0.25
.Lc_1_3:    .double 0.333333333333333333333
.Lc_1_6:    .double 0.166666666666666666667
.Lc_5_6:    .double 0.833333333333333333333
.Lc_7_6:    .double 1.166666666666666666667
.Lc_11_6:   .double 1.833333333333333333333
.Lc_13_12:  .double 1.083333333333333333333
.Leps:      .double 1e-36
.Lgp1:      .double 0.1
.Lgp2:      .double 0.6
.Lgp3:      .double 0.3
.Lgm1:      .double 0.3
.Lgm2:      .double 0.6
.Lgm3:      .double 0.1
.Labsmask:  .quad 0x7fffffffffffffff
            .quad 0x7fffffffffffffff
