/* spark_weno: WENO-Z reconstruction (AT&T syntax, SysV x86-64) */

    .section .rodata
    .align 8
const1_3:    .double 0.3333333333333333
const7_6:    .double 1.1666666666666667
const11_6:   .double 1.8333333333333333
const1_6:    .double 0.16666666666666666
const5_6:    .double 0.8333333333333334
const13_12:  .double 1.0833333333333333
const1_4:    .double 0.25
const2:      .double 2.0
const3:      .double 3.0
const4:      .double 4.0
const1:      .double 1.0
eps_const:   .double 1e-36
    .align 16
absmask:     .quad 0x7fffffffffffffff
             .quad 0x7fffffffffffffff
gammaP1:     .double 0.1
gammaP2:     .double 0.6
gammaP3:     .double 0.3
gammaM1:     .double 0.3
gammaM2:     .double 0.6
gammaM3:     .double 0.1

/*
 * Fixed register usage inside the RECON macro (no calls, fully
 * branchless, so reuse across invocations is always safe):
 *   xmm0..xmm4 : qm2, qm1, q0, qp1, qp2   (never clobbered elsewhere)
 *   xmm5..xmm15: scratch
 * Stack (relative to the rsp value established in the prologue, never
 * changed inside the per-cell loop):
 *   0(%rsp)  : smalldens
 *   8(%rsp)  : smallpres
 *   16(%rsp) : scratch for u+ raw value
 *   24(%rsp) : scratch for u- raw value
 */

    .macro RECON VOFF, CLAMP
    vmovsd      \VOFF(%rbx), %xmm0
    vmovsd   56+\VOFF(%rbx), %xmm1
    vmovsd  112+\VOFF(%rbx), %xmm2
    vmovsd  168+\VOFF(%rbx), %xmm3
    vmovsd  224+\VOFF(%rbx), %xmm4

    /* beta1 */
    vmulsd  const2(%rip), %xmm1, %xmm5
    vsubsd  %xmm5, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  const13_12(%rip), %xmm5, %xmm5

    vmulsd  const4(%rip), %xmm1, %xmm6
    vsubsd  %xmm6, %xmm0, %xmm6
    vmulsd  const3(%rip), %xmm2, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  const1_4(%rip), %xmm6, %xmm6

    vaddsd  %xmm6, %xmm5, %xmm5          /* beta1 -> xmm5 */

    /* beta2 */
    vmulsd  const2(%rip), %xmm2, %xmm6
    vsubsd  %xmm6, %xmm1, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  const13_12(%rip), %xmm6, %xmm6

    vsubsd  %xmm3, %xmm1, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  const1_4(%rip), %xmm7, %xmm7

    vaddsd  %xmm7, %xmm6, %xmm6          /* beta2 -> xmm6 */

    /* beta3 */
    vmulsd  const2(%rip), %xmm3, %xmm7
    vsubsd  %xmm7, %xmm2, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  const13_12(%rip), %xmm7, %xmm7

    vmulsd  const3(%rip), %xmm2, %xmm8
    vmulsd  const4(%rip), %xmm3, %xmm9
    vsubsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm4, %xmm8, %xmm8
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  const1_4(%rip), %xmm8, %xmm8

    vaddsd  %xmm8, %xmm7, %xmm7          /* beta3 -> xmm7 */

    vsubsd  %xmm7, %xmm5, %xmm8
    vandpd  absmask(%rip), %xmm8, %xmm8  /* tau5 -> xmm8 */

    vaddsd  eps_const(%rip), %xmm5, %xmm9
    vdivsd  %xmm9, %xmm8, %xmm10
    vaddsd  const1(%rip), %xmm10, %xmm10 /* F1 -> xmm10 */

    vaddsd  eps_const(%rip), %xmm6, %xmm9
    vdivsd  %xmm9, %xmm8, %xmm11
    vaddsd  const1(%rip), %xmm11, %xmm11 /* F2 -> xmm11 */

    vaddsd  eps_const(%rip), %xmm7, %xmm9
    vdivsd  %xmm9, %xmm8, %xmm12
    vaddsd  const1(%rip), %xmm12, %xmm12 /* F3 -> xmm12 */

    /* ---------------- plus side (right face, P) ---------------- */
    vmulsd  gammaP1(%rip), %xmm10, %xmm5
    vmulsd  gammaP2(%rip), %xmm11, %xmm6
    vmulsd  gammaP3(%rip), %xmm12, %xmm7
    vaddsd  %xmm6, %xmm5, %xmm13
    vaddsd  %xmm7, %xmm13, %xmm13         /* sumP */
    vdivsd  %xmm13, %xmm5, %xmm5          /* omegaP1 */
    vdivsd  %xmm13, %xmm6, %xmm6          /* omegaP2 */
    vdivsd  %xmm13, %xmm7, %xmm7          /* omegaP3 */

    vmulsd  const1_3(%rip), %xmm0, %xmm9
    vmulsd  const7_6(%rip), %xmm1, %xmm14
    vsubsd  %xmm14, %xmm9, %xmm9
    vmulsd  const11_6(%rip), %xmm2, %xmm14
    vaddsd  %xmm14, %xmm9, %xmm9           /* P1 */
    vmulsd  %xmm9, %xmm5, %xmm15           /* accum = omegaP1*P1 */

    vmulsd  const1_6(%rip), %xmm1, %xmm9
    vmulsd  const5_6(%rip), %xmm2, %xmm14
    vsubsd  %xmm9, %xmm14, %xmm9
    vmulsd  const1_3(%rip), %xmm3, %xmm14
    vaddsd  %xmm14, %xmm9, %xmm9            /* P2 */
    vmulsd  %xmm9, %xmm6, %xmm9
    vaddsd  %xmm9, %xmm15, %xmm15

    vmulsd  const1_3(%rip), %xmm2, %xmm9
    vmulsd  const5_6(%rip), %xmm3, %xmm14
    vaddsd  %xmm14, %xmm9, %xmm9
    vmulsd  const1_6(%rip), %xmm4, %xmm14
    vsubsd  %xmm14, %xmm9, %xmm9             /* P3 */
    vmulsd  %xmm9, %xmm7, %xmm9
    vaddsd  %xmm9, %xmm15, %xmm15             /* sumP_weighted */

    vmulsd  (%r12), %xmm15, %xmm15            /* f*sumP_weighted */
    vmovsd  const1(%rip), %xmm9
    vsubsd  (%r12), %xmm9, %xmm9               /* 1-f */
    vmulsd  %xmm2, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm15, %xmm15               /* u+ raw */
    vmovsd  %xmm15, 16(%rsp)

    /* ---------------- minus side (left face, M) ---------------- */
    vmulsd  gammaM1(%rip), %xmm10, %xmm5
    vmulsd  gammaM2(%rip), %xmm11, %xmm6
    vmulsd  gammaM3(%rip), %xmm12, %xmm7
    vaddsd  %xmm6, %xmm5, %xmm13
    vaddsd  %xmm7, %xmm13, %xmm13         /* sumM */
    vdivsd  %xmm13, %xmm5, %xmm5          /* omegaM1 */
    vdivsd  %xmm13, %xmm6, %xmm6          /* omegaM2 */
    vdivsd  %xmm13, %xmm7, %xmm7          /* omegaM3 */

    vmulsd  const1_6(%rip), %xmm0, %xmm9
    vmulsd  const5_6(%rip), %xmm1, %xmm14
    vsubsd  %xmm9, %xmm14, %xmm9
    vmulsd  const1_3(%rip), %xmm2, %xmm14
    vaddsd  %xmm14, %xmm9, %xmm9            /* M1 */
    vmulsd  %xmm9, %xmm5, %xmm15            /* accum = omegaM1*M1 */

    vmulsd  const1_3(%rip), %xmm1, %xmm9
    vmulsd  const5_6(%rip), %xmm2, %xmm14
    vaddsd  %xmm14, %xmm9, %xmm9
    vmulsd  const1_6(%rip), %xmm3, %xmm14
    vsubsd  %xmm14, %xmm9, %xmm9              /* M2 */
    vmulsd  %xmm9, %xmm6, %xmm9
    vaddsd  %xmm9, %xmm15, %xmm15

    vmulsd  const11_6(%rip), %xmm2, %xmm9
    vmulsd  const7_6(%rip), %xmm3, %xmm14
    vsubsd  %xmm14, %xmm9, %xmm9
    vmulsd  const1_3(%rip), %xmm4, %xmm14
    vaddsd  %xmm14, %xmm9, %xmm9                /* M3 */
    vmulsd  %xmm9, %xmm7, %xmm9
    vaddsd  %xmm9, %xmm15, %xmm15                /* sumM_weighted */

    vmulsd  (%r12), %xmm15, %xmm15               /* f*sumM_weighted */
    vmovsd  const1(%rip), %xmm9
    vsubsd  (%r12), %xmm9, %xmm9                  /* 1-f */
    vmulsd  %xmm2, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm15, %xmm15                  /* u- raw */
    vmovsd  %xmm15, 24(%rsp)

    /* ---------------- final branchless select ---------------- */
    vmovsd  16(%rsp), %xmm5       /* u+ raw */
    vmovsd  24(%rsp), %xmm6       /* u- raw */
    vsubsd  %xmm2, %xmm5, %xmm7    /* u+ - q0 */
    vsubsd  %xmm6, %xmm2, %xmm8    /* q0 - u- */
    vmulsd  %xmm8, %xmm7, %xmm7     /* product */
    vxorpd  %xmm9, %xmm9, %xmm9
    vcmpsd  $2, %xmm9, %xmm7, %xmm9 /* mask = (product <= 0) */

    vandpd  %xmm9, %xmm2, %xmm10
    vandnpd %xmm5, %xmm9, %xmm11
    vorpd   %xmm11, %xmm10, %xmm5   /* final u+ */

    vandpd  %xmm9, %xmm2, %xmm10
    vandnpd %xmm6, %xmm9, %xmm11
    vorpd   %xmm11, %xmm10, %xmm6   /* final u- */

    .if \CLAMP == 1
    vmaxsd  0(%rsp), %xmm5, %xmm5
    vmaxsd  0(%rsp), %xmm6, %xmm6
    .endif
    .if \CLAMP == 2
    vmaxsd  8(%rsp), %xmm5, %xmm5
    vmaxsd  8(%rsp), %xmm6, %xmm6
    .endif

    vmovsd  %xmm5, \VOFF(%r14)   /* qp */
    vmovsd  %xmm6, \VOFF(%r13)   /* qm */
    .endm

    .text
    .globl spark_weno
    .type spark_weno,@function
spark_weno:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $32, %rsp

    vmovsd  %xmm0, 0(%rsp)      /* smalldens */
    vmovsd  %xmm1, 8(%rsp)      /* smallpres */

    mov     %rsi, %rbx          /* p0 tracker: q + 56*i */
    mov     %rdx, %r12          /* flat + i */
    mov     %rcx, %r13          /* qm + 7*i */
    mov     %r8,  %r14          /* qp + 7*i */
    mov     %rdi, %r15          /* remaining cell count */

.Lcellloop:
    test    %r15, %r15
    jz      .Ldone

    RECON 0, 1
    RECON 8, 0
    RECON 16, 0
    RECON 24, 0
    RECON 32, 2
    RECON 40, 0
    RECON 48, 0

    add     $56, %rbx
    add     $8,  %r12
    add     $56, %r13
    add     $56, %r14
    dec     %r15
    jmp     .Lcellloop

.Ldone:
    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size spark_weno, .-spark_weno
