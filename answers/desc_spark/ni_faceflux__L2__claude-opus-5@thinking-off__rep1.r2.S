// ni_faceflux: face fluxes of a compressible-flow solver (WENO + HLLC/HLL)
//
// void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
//                  double tiny, double smalldens, double smallpres,
//                  double cvisc, double *flux)
//
// Integer args: n(rdi), q(rsi), shock(rdx), hybrid(rcx), flux(r8)
// FP args:      tiny(xmm0), smalldens(xmm1), smallpres(xmm2), cvisc(xmm3)

    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

// ---- frame layout (all negative offsets from %rbp) ----
// Callee-saved registers get their own slots so that nothing collides.
    .set   OFF_SVBX,   -8          // saved rbx
    .set   OFF_SV12,   -16         // saved r12
    .set   OFF_SV13,   -24         // saved r13
    .set   OFF_SV14,   -32         // saved r14
    .set   OFF_SV15,   -40         // saved r15

    .set   OFF_N,      -48
    .set   OFF_Q,      -56         // pointer to cell 0
    .set   OFF_SHOCK,  -64         // pointer to shock of cell 0
    .set   OFF_HYB,    -72
    .set   OFF_FLUX,   -80
    .set   OFF_TINY,   -88
    .set   OFF_SDENS,  -96
    .set   OFF_SPRES,  -104
    .set   OFF_CVISC,  -112
    .set   OFF_F,      -120        // current face index
    .set   OFF_CELL,   -128        // cell index for reconstruction
    .set   OFF_FLAT,   -136        // flattening factor
    .set   OFF_ZERO,   -144        // zero-flux flag
    .set   OFF_SCR,    -256        // scratch doubles (12 used)
    .set   OFF_QP,     -320        // Q+ of reconstructed cell (7 doubles)
    .set   OFF_QM,     -384        // Q- of reconstructed cell (7 doubles)
    .set   OFF_VL,     -448        // left face state (7)
    .set   OFF_VR,     -512        // right face state (7)
    .set   OFF_FL,     -576        // F_L (5)
    .set   OFF_FR,     -640        // F_R (5)
    .set   OFF_UL,     -704        // U_L (5)
    .set   OFF_UR,     -768        // U_R (5)
    .set   OFF_USL,    -832        // U*_L (5)
    .set   OFF_USR,    -896        // U*_R (5)
    .set   OFF_RES,    -960        // resulting flux (5)
    .set   FRAMESZ,    1088        // > 960, multiple of 16

// scratch slot meanings (OFF_SCR + k*8)
//  0: cL   1: cR   2: SL   3: SR   4: EL   5: ER
//  6: NL   7: NR   8: qstar  9: pstar  10: nu  11: EA

ni_faceflux:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $FRAMESZ, %rsp

    // save callee-saved registers into dedicated frame slots
    movq    %rbx, OFF_SVBX(%rbp)
    movq    %r12, OFF_SV12(%rbp)
    movq    %r13, OFF_SV13(%rbp)
    movq    %r14, OFF_SV14(%rbp)
    movq    %r15, OFF_SV15(%rbp)

    movq    %rdi, OFF_N(%rbp)
    movq    %rcx, OFF_HYB(%rbp)
    movq    %r8,  OFF_FLUX(%rbp)
    vmovsd  %xmm0, OFF_TINY(%rbp)
    vmovsd  %xmm1, OFF_SDENS(%rbp)
    vmovsd  %xmm2, OFF_SPRES(%rbp)
    vmovsd  %xmm3, OFF_CVISC(%rbp)

    // q base: cell i at q + 168 + i*56
    addq    $168, %rsi
    movq    %rsi, OFF_Q(%rbp)
    // shock base: cell i at shock + 8 + i*8
    addq    $8, %rdx
    movq    %rdx, OFF_SHOCK(%rbp)

    movq    $0, OFF_F(%rbp)

//==========================================================
// main loop over faces f = 0 .. n
//==========================================================
.Lface_loop:
    movq    OFF_F(%rbp), %rbx

    // VL = Q+ of cell A = f-1
    movq    %rbx, %rax
    decq    %rax
    movq    %rax, OFF_CELL(%rbp)
    call    .Lreconstruct
    leaq    OFF_QP(%rbp), %rsi
    leaq    OFF_VL(%rbp), %rdi
    call    .Lcopy7

    // VR = Q- of cell B = f
    movq    OFF_F(%rbp), %rax
    movq    %rax, OFF_CELL(%rbp)
    call    .Lreconstruct
    leaq    OFF_QM(%rbp), %rsi
    leaq    OFF_VR(%rbp), %rdi
    call    .Lcopy7

    // floor density and pressure
    vmovsd  OFF_SDENS(%rbp), %xmm7
    vmovsd  OFF_SPRES(%rbp), %xmm8
    vmovsd  OFF_VL+0(%rbp), %xmm0
    vmaxsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_VL+0(%rbp)
    vmovsd  OFF_VL+32(%rbp), %xmm0
    vmaxsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_VL+32(%rbp)
    vmovsd  OFF_VR+0(%rbp), %xmm0
    vmaxsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_VR+0(%rbp)
    vmovsd  OFF_VR+32(%rbp), %xmm0
    vmaxsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_VR+32(%rbp)

    // zero-flux test: (0 < rho_s < tau) or (0 < p_s < tau) on either side
    movq    $0, OFF_ZERO(%rbp)
    vmovsd  OFF_VL+0(%rbp), %xmm0
    call    .Lchk
    vmovsd  OFF_VL+32(%rbp), %xmm0
    call    .Lchk
    vmovsd  OFF_VR+0(%rbp), %xmm0
    call    .Lchk
    vmovsd  OFF_VR+32(%rbp), %xmm0
    call    .Lchk

    cmpq    $0, OFF_ZERO(%rbp)
    jz      .Lriemann

    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_RES+0(%rbp)
    vmovsd  %xmm0, OFF_RES+8(%rbp)
    vmovsd  %xmm0, OFF_RES+16(%rbp)
    vmovsd  %xmm0, OFF_RES+24(%rbp)
    vmovsd  %xmm0, OFF_RES+32(%rbp)
    jmp     .Lvisc

.Lriemann:
    // sound speeds
    vmovsd  OFF_VL+40(%rbp), %xmm0
    vmulsd  OFF_VL+32(%rbp), %xmm0, %xmm0
    vdivsd  OFF_VL+0(%rbp), %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_SCR+0(%rbp)
    vmovsd  OFF_VR+40(%rbp), %xmm1
    vmulsd  OFF_VR+32(%rbp), %xmm1, %xmm1
    vdivsd  OFF_VR+0(%rbp), %xmm1, %xmm1
    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, OFF_SCR+8(%rbp)

    // SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR)
    vmovsd  OFF_VL+8(%rbp), %xmm2
    vmovsd  OFF_VR+8(%rbp), %xmm3
    vsubsd  %xmm0, %xmm2, %xmm4
    vsubsd  %xmm1, %xmm3, %xmm5
    vminsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm0, %xmm2, %xmm6
    vaddsd  %xmm1, %xmm3, %xmm7
    vmaxsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm4, OFF_SCR+16(%rbp)
    vmovsd  %xmm6, OFF_SCR+24(%rbp)

    // energies
    leaq    OFF_VL(%rbp), %rsi
    call    .Lenergy
    vmovsd  %xmm0, OFF_SCR+32(%rbp)
    leaq    OFF_VR(%rbp), %rsi
    call    .Lenergy
    vmovsd  %xmm0, OFF_SCR+40(%rbp)

    // conserved states
    leaq    OFF_VL(%rbp), %rsi
    leaq    OFF_UL(%rbp), %rdi
    vmovsd  OFF_SCR+32(%rbp), %xmm0
    call    .Lmakeu
    leaq    OFF_VR(%rbp), %rsi
    leaq    OFF_UR(%rbp), %rdi
    vmovsd  OFF_SCR+40(%rbp), %xmm0
    call    .Lmakeu

    // physical fluxes
    leaq    OFF_VL(%rbp), %rsi
    leaq    OFF_FL(%rbp), %rdi
    vmovsd  OFF_SCR+32(%rbp), %xmm0
    call    .Lmakef
    leaq    OFF_VR(%rbp), %rsi
    leaq    OFF_FR(%rbp), %rdi
    vmovsd  OFF_SCR+40(%rbp), %xmm0
    call    .Lmakef

    // q* and p*
    vmovsd  OFF_SCR+16(%rbp), %xmm4         // SL
    vmovsd  OFF_SCR+24(%rbp), %xmm6         // SR
    vmovsd  OFF_VL+0(%rbp), %xmm8           // rhoL
    vmovsd  OFF_VR+0(%rbp), %xmm9           // rhoR
    vmovsd  OFF_VL+8(%rbp), %xmm10          // uL
    vmovsd  OFF_VR+8(%rbp), %xmm11          // uR
    vsubsd  %xmm10, %xmm4, %xmm12           // NL = SL-uL
    vsubsd  %xmm11, %xmm6, %xmm13           // NR = SR-uR
    vmovsd  %xmm12, OFF_SCR+48(%rbp)
    vmovsd  %xmm13, OFF_SCR+56(%rbp)
    vmulsd  %xmm9, %xmm13, %xmm0            // rhoR*NR
    vmulsd  %xmm8, %xmm12, %xmm1            // rhoL*NL
    vsubsd  %xmm1, %xmm0, %xmm2             // denominator
    vmulsd  %xmm11, %xmm0, %xmm3
    vmulsd  %xmm10, %xmm1, %xmm5
    vsubsd  %xmm5, %xmm3, %xmm3
    vaddsd  OFF_VL+32(%rbp), %xmm3, %xmm3
    vsubsd  OFF_VR+32(%rbp), %xmm3, %xmm3
    vdivsd  %xmm2, %xmm3, %xmm3             // qstar
    vmovsd  %xmm3, OFF_SCR+64(%rbp)

    vsubsd  %xmm10, %xmm3, %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  OFF_VL+32(%rbp), %xmm0, %xmm0   // pstar
    vmovsd  %xmm0, OFF_SCR+72(%rbp)

    // starred conserved states
    leaq    OFF_VL(%rbp), %rsi
    leaq    OFF_USL(%rbp), %rdi
    vmovsd  OFF_SCR+32(%rbp), %xmm0
    vmovsd  OFF_SCR+48(%rbp), %xmm1
    vmovsd  OFF_SCR+16(%rbp), %xmm2
    call    .Lmakeustar
    leaq    OFF_VR(%rbp), %rsi
    leaq    OFF_USR(%rbp), %rdi
    vmovsd  OFF_SCR+40(%rbp), %xmm0
    vmovsd  OFF_SCR+56(%rbp), %xmm1
    vmovsd  OFF_SCR+24(%rbp), %xmm2
    call    .Lmakeustar

    // hybrid selection
    cmpq    $0, OFF_HYB(%rbp)
    jz      .Lhllc
    movq    OFF_SHOCK(%rbp), %rax
    movq    OFF_F(%rbp), %rbx
    movq    -8(%rax,%rbx,8), %rcx
    orq     (%rax,%rbx,8), %rcx
    testq   %rcx, %rcx
    jnz     .Lhll

.Lhllc:
    vxorpd  %xmm15, %xmm15, %xmm15
    vmovsd  OFF_SCR+16(%rbp), %xmm4         // SL
    vcomisd %xmm15, %xmm4
    jb      .Lhllc_1
    leaq    OFF_FL(%rbp), %rsi
    call    .Lcopy5
    jmp     .Lvisc
.Lhllc_1:
    vmovsd  OFF_SCR+64(%rbp), %xmm3         // qstar
    vcomisd %xmm15, %xmm3
    jb      .Lhllc_2
    leaq    OFF_FL(%rbp), %rsi
    leaq    OFF_USL(%rbp), %rdi
    leaq    OFF_UL(%rbp), %rcx
    vmovsd  OFF_SCR+16(%rbp), %xmm0
    call    .Lcombine
    jmp     .Lvisc
.Lhllc_2:
    vmovsd  OFF_SCR+24(%rbp), %xmm6         // SR
    vcomisd %xmm15, %xmm6
    jb      .Lhllc_3
    leaq    OFF_FR(%rbp), %rsi
    leaq    OFF_USR(%rbp), %rdi
    leaq    OFF_UR(%rbp), %rcx
    vmovsd  OFF_SCR+24(%rbp), %xmm0
    call    .Lcombine
    jmp     .Lvisc
.Lhllc_3:
    leaq    OFF_FR(%rbp), %rsi
    call    .Lcopy5
    jmp     .Lvisc

.Lhll:
    vxorpd  %xmm15, %xmm15, %xmm15
    vmovsd  OFF_SCR+16(%rbp), %xmm4
    vcomisd %xmm15, %xmm4
    jbe     .Lhll_1
    leaq    OFF_FL(%rbp), %rsi
    call    .Lcopy5
    jmp     .Lvisc
.Lhll_1:
    vmovsd  OFF_SCR+24(%rbp), %xmm6
    vcomisd %xmm15, %xmm6
    jae     .Lhll_2
    leaq    OFF_FR(%rbp), %rsi
    call    .Lcopy5
    jmp     .Lvisc
.Lhll_2:
    vmovsd  OFF_SCR+16(%rbp), %xmm4
    vmovsd  OFF_SCR+24(%rbp), %xmm6
    vsubsd  %xmm4, %xmm6, %xmm7             // SR-SL
    vmulsd  %xmm4, %xmm6, %xmm8             // SR*SL
    xorl    %eax, %eax
.Lhll_loop:
    vmovsd  OFF_FL(%rbp,%rax,8), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    vmovsd  OFF_FR(%rbp,%rax,8), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  OFF_UR(%rbp,%rax,8), %xmm2
    vsubsd  OFF_UL(%rbp,%rax,8), %xmm2, %xmm2
    vmulsd  %xmm8, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, OFF_RES(%rbp,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jb      .Lhll_loop
    jmp     .Lvisc

//----------------------------------------------------------
// artificial viscosity from unreconstructed cells A = f-1, B = f
//----------------------------------------------------------
.Lvisc:
    movq    OFF_Q(%rbp), %rsi
    movq    OFF_F(%rbp), %rbx
    imulq   $56, %rbx, %rax
    leaq    (%rsi,%rax), %r9                // cell B
    leaq    -56(%r9), %r8                   // cell A

    vmovsd  8(%r8), %xmm0
    vsubsd  8(%r9), %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vmaxsd  %xmm1, %xmm0, %xmm0
    vmulsd  OFF_CVISC(%rbp), %xmm0, %xmm14  // nu
    vmovsd  %xmm14, OFF_SCR+80(%rbp)

    // mass
    vmovsd  0(%r8), %xmm2
    vsubsd  0(%r9), %xmm2, %xmm2
    vmulsd  %xmm14, %xmm2, %xmm2
    vaddsd  OFF_RES+0(%rbp), %xmm2, %xmm2
    vmovsd  %xmm2, OFF_RES+0(%rbp)

    // momenta
    vmovsd  0(%r8), %xmm3
    vmovsd  0(%r9), %xmm4
    xorl    %eax, %eax
.Lvisc_mom:
    vmovsd  8(%r8,%rax,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vmovsd  8(%r9,%rax,8), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm14, %xmm5, %xmm5
    vaddsd  OFF_RES+8(%rbp,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, OFF_RES+8(%rbp,%rax,8)
    incq    %rax
    cmpq    $3, %rax
    jb      .Lvisc_mom

    // energy
    movq    %r9, %r13
    movq    %r8, %rsi
    call    .Lenergy
    vmovsd  %xmm0, OFF_SCR+88(%rbp)
    movq    %r13, %rsi
    call    .Lenergy
    vmovsd  OFF_SCR+88(%rbp), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vmulsd  OFF_SCR+80(%rbp), %xmm1, %xmm1
    vaddsd  OFF_RES+32(%rbp), %xmm1, %xmm1
    vmovsd  %xmm1, OFF_RES+32(%rbp)

    // store
    movq    OFF_FLUX(%rbp), %rdi
    movq    OFF_F(%rbp), %rbx
    leaq    (%rbx,%rbx,4), %rax
    leaq    (%rdi,%rax,8), %rdi
    vmovsd  OFF_RES+0(%rbp), %xmm0
    vmovsd  %xmm0, 0(%rdi)
    vmovsd  OFF_RES+8(%rbp), %xmm0
    vmovsd  %xmm0, 8(%rdi)
    vmovsd  OFF_RES+16(%rbp), %xmm0
    vmovsd  %xmm0, 16(%rdi)
    vmovsd  OFF_RES+24(%rbp), %xmm0
    vmovsd  %xmm0, 24(%rdi)
    vmovsd  OFF_RES+32(%rbp), %xmm0
    vmovsd  %xmm0, 32(%rdi)

    movq    OFF_F(%rbp), %rbx
    incq    %rbx
    movq    %rbx, OFF_F(%rbp)
    cmpq    OFF_N(%rbp), %rbx
    jle     .Lface_loop

    // restore callee-saved registers
    movq    OFF_SVBX(%rbp), %rbx
    movq    OFF_SV12(%rbp), %r12
    movq    OFF_SV13(%rbp), %r13
    movq    OFF_SV14(%rbp), %r14
    movq    OFF_SV15(%rbp), %r15

    movq    %rbp, %rsp
    popq    %rbp
    ret

//==========================================================
// .Lchk : if (0 < x < tiny) set OFF_ZERO = 1 ; x in xmm0
//==========================================================
.Lchk:
    vxorpd  %xmm10, %xmm10, %xmm10
    vcomisd %xmm10, %xmm0
    jbe     .Lchk_done
    vmovsd  OFF_TINY(%rbp), %xmm9
    vcomisd %xmm0, %xmm9
    jbe     .Lchk_done
    movq    $1, OFF_ZERO(%rbp)
.Lchk_done:
    ret

//==========================================================
// .Lcopy5 : RES = [rsi]
//==========================================================
.Lcopy5:
    vmovsd  0(%rsi), %xmm0
    vmovsd  %xmm0, OFF_RES+0(%rbp)
    vmovsd  8(%rsi), %xmm0
    vmovsd  %xmm0, OFF_RES+8(%rbp)
    vmovsd  16(%rsi), %xmm0
    vmovsd  %xmm0, OFF_RES+16(%rbp)
    vmovsd  24(%rsi), %xmm0
    vmovsd  %xmm0, OFF_RES+24(%rbp)
    vmovsd  32(%rsi), %xmm0
    vmovsd  %xmm0, OFF_RES+32(%rbp)
    ret

//==========================================================
// .Lcopy7 : [rdi] = [rsi] (7 doubles)
//==========================================================
.Lcopy7:
    xorl    %eax, %eax
.Lcopy7_loop:
    vmovsd  (%rsi,%rax,8), %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    incq    %rax
    cmpq    $7, %rax
    jb      .Lcopy7_loop
    ret

//==========================================================
// .Lcombine : RES = [rsi] + xmm0*([rdi] - [rcx])
//==========================================================
.Lcombine:
    xorl    %eax, %eax
.Lcomb_loop:
    vmovsd  (%rdi,%rax,8), %xmm1
    vsubsd  (%rcx,%rax,8), %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rsi,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, OFF_RES(%rbp,%rax,8)
    incq    %rax
    cmpq    $5, %rax
    jb      .Lcomb_loop
    ret

//==========================================================
// .Lenergy : E = 0.5*rho*(u^2+v^2+w^2) + eps ; rsi -> state
//==========================================================
.Lenergy:
    vmovsd  8(%rsi), %xmm0
    vmulsd  %xmm0, %xmm0, %xmm0
    vmovsd  16(%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  24(%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  0(%rsi), %xmm0, %xmm0
    vmulsd  .LC_half(%rip), %xmm0, %xmm0
    vaddsd  48(%rsi), %xmm0, %xmm0
    ret

//==========================================================
// .Lmakeu : U = (rho, rho*u, rho*v, rho*w, E)
//==========================================================
.Lmakeu:
    vmovsd  0(%rsi), %xmm1
    vmovsd  %xmm1, 0(%rdi)
    vmovsd  8(%rsi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, 8(%rdi)
    vmovsd  16(%rsi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, 16(%rdi)
    vmovsd  24(%rsi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, 24(%rdi)
    vmovsd  %xmm0, 32(%rdi)
    ret

//==========================================================
// .Lmakef : F = (rho*u, rho*u*u+p, rho*u*v, rho*u*w, (E+p)*u)
//==========================================================
.Lmakef:
    vmovsd  0(%rsi), %xmm1
    vmovsd  8(%rsi), %xmm2
    vmovsd  32(%rsi), %xmm3
    vmulsd  %xmm1, %xmm2, %xmm4
    vmovsd  %xmm4, 0(%rdi)
    vmulsd  %xmm2, %xmm4, %xmm5
    vaddsd  %xmm3, %xmm5, %xmm5
    vmovsd  %xmm5, 8(%rdi)
    vmovsd  16(%rsi), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, 16(%rdi)
    vmovsd  24(%rsi), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, 24(%rdi)
    vaddsd  %xmm3, %xmm0, %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vmovsd  %xmm5, 32(%rdi)
    ret

//==========================================================
// .Lmakeustar :
//   D = S - q*
//   U* = (rho*N/D, (rho*N/D)*q*, rho*v*N/D, rho*w*N/D,
//         (E*N + p* q* - p u)/D)
//   rsi -> state, rdi -> dest, xmm0 = E, xmm1 = N, xmm2 = S
//==========================================================
.Lmakeustar:
    vmovsd  OFF_SCR+64(%rbp), %xmm3         // qstar
    vsubsd  %xmm3, %xmm2, %xmm4             // D
    vmovsd  0(%rsi), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm6
    vdivsd  %xmm4, %xmm6, %xmm6             // rho*N/D
    vmovsd  %xmm6, 0(%rdi)
    vmulsd  %xmm3, %xmm6, %xmm7
    vmovsd  %xmm7, 8(%rdi)
    vmovsd  16(%rsi), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, 16(%rdi)
    vmovsd  24(%rsi), %xmm7
    vmulsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, 24(%rdi)
    vmulsd  %xmm1, %xmm0, %xmm7             // E*N
    vmovsd  OFF_SCR+72(%rbp), %xmm8
    vmulsd  %xmm3, %xmm8, %xmm8             // p* q*
    vaddsd  %xmm8, %xmm7, %xmm7
    vmovsd  32(%rsi), %xmm8
    vmulsd  8(%rsi), %xmm8, %xmm8           // p u
    vsubsd  %xmm8, %xmm7, %xmm7
    vdivsd  %xmm4, %xmm7, %xmm7
    vmovsd  %xmm7, 32(%rdi)
    ret

//==========================================================
// .Lreconstruct
//   Input : OFF_CELL(%rbp) = cell index C
//   Output: OFF_QP(%rbp)[0..6] = Q+ of cell C
//           OFF_QM(%rbp)[0..6] = Q- of cell C
//   Uses r12 (variable index), r13 (cell base), r14 (var ptr) which are
//   saved/restored around the loop below the current stack pointer.
//==========================================================
.Lreconstruct:
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    OFF_Q(%rbp), %rsi
    movq    OFF_CELL(%rbp), %rax
    imulq   $56, %rax, %rax
    addq    %rax, %rsi
    movq    %rsi, %r13                      // base of cell C

    //---------------- flattening ----------------
    // dp = |p_{C+1} - p_{C-1}|
    vmovsd  88(%r13), %xmm0                 // p of C+1  (56+32)
    vsubsd  -24(%r13), %xmm0, %xmm0         // p of C-1  (-56+32)
    vandpd  .LC_absmask(%rip), %xmm0, %xmm0
    // den = max(eta, |p_{C+2} - p_{C-2}|)
    vmovsd  144(%r13), %xmm1                // 112+32
    vsubsd  -80(%r13), %xmm1, %xmm1         // -112+32
    vandpd  .LC_absmask(%rip), %xmm1, %xmm1
    vmovsd  .LC_eta(%rip), %xmm2
    vmaxsd  %xmm2, %xmm1, %xmm1
    vdivsd  %xmm1, %xmm0, %xmm3             // b
    // Z = dp / (gamma_C * p_C)
    vmovsd  40(%r13), %xmm4
    vmulsd  32(%r13), %xmm4, %xmm4
    vdivsd  %xmm4, %xmm0, %xmm5             // Z
    // a = max(0, min(1, (0.85-b)/0.10))
    vmovsd  .LC_p85(%rip), %xmm6
    vsubsd  %xmm3, %xmm6, %xmm6
    vmulsd  .LC_inv010(%rip), %xmm6, %xmm6
    vmovsd  .LC_one(%rip), %xmm7
    vminsd  %xmm7, %xmm6, %xmm6
    vxorpd  %xmm8, %xmm8, %xmm8
    vmaxsd  %xmm8, %xmm6, %xmm6             // a
    // if u_{C+1} < u_C : f = max(a, min(1,(0.75-Z)/0.5)) else f = 1
    vmovsd  64(%r13), %xmm9                 // u of C+1 (56+8)
    vmovsd  8(%r13), %xmm10                 // u of C
    vcomisd %xmm9, %xmm10
    jbe     .Lflat_one
    vmovsd  .LC_p75(%rip), %xmm11
    vsubsd  %xmm5, %xmm11, %xmm11
    vmulsd  .LC_inv050(%rip), %xmm11, %xmm11
    vminsd  %xmm7, %xmm11, %xmm11
    vmaxsd  %xmm6, %xmm11, %xmm11
    vmovsd  %xmm11, OFF_FLAT(%rbp)
    jmp     .Lflat_done
.Lflat_one:
    vmovsd  .LC_one(%rip), %xmm11
    vmovsd  %xmm11, OFF_FLAT(%rbp)
.Lflat_done:

    //---------------- WENO over the 7 variables ----------------
    xorl    %r12d, %r12d                    // variable index
.Lvar_loop:
    leaq    (%r13,%r12,8), %r14             // &q_0 of this variable
    vmovsd  -112(%r14), %xmm0               // q_{-2}
    vmovsd  -56(%r14), %xmm1                // q_{-1}
    vmovsd  0(%r14), %xmm2                  // q_0
    vmovsd  56(%r14), %xmm3                 // q_{+1}
    vmovsd  112(%r14), %xmm4                // q_{+2}

    // beta1 = 13/12 (q_{-2}-2q_{-1}+q_0)^2 + 1/4 (q_{-2}-4q_{-1}+3q_0)^2
    vaddsd  %xmm1, %xmm1, %xmm5
    vsubsd  %xmm5, %xmm0, %xmm5
    vaddsd  %xmm2, %xmm5, %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vmulsd  .LC_13_12(%rip), %xmm5, %xmm5
    vmovsd  .LC_four(%rip), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm0, %xmm6
    vmovsd  .LC_three(%rip), %xmm7
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_quarter(%rip), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5             // beta1 -> xmm5

    // beta2 = 13/12 (q_{-1}-2q_0+q_{+1})^2 + 1/4 (q_{-1}-q_{+1})^2
    vaddsd  %xmm2, %xmm2, %xmm6
    vsubsd  %xmm6, %xmm1, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmulsd  .LC_13_12(%rip), %xmm6, %xmm6
    vsubsd  %xmm3, %xmm1, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LC_quarter(%rip), %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6             // beta2 -> xmm6

    // beta3 = 13/12 (q_0-2q_{+1}+q_{+2})^2 + 1/4 (3q_0-4q_{+1}+q_{+2})^2
    vaddsd  %xmm3, %xmm3, %xmm7
    vsubsd  %xmm7, %xmm2, %xmm7
    vaddsd  %xmm4, %xmm7, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vmulsd  .LC_13_12(%rip), %xmm7, %xmm7
    vmovsd  .LC_three(%rip), %xmm8
    vmulsd  %xmm2, %xmm8, %xmm8
    vmovsd  .LC_four(%rip), %xmm9
    vmulsd  %xmm3, %xmm9, %xmm9
    vsubsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm4, %xmm8, %xmm8
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  .LC_quarter(%rip), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7             // beta3 -> xmm7

    // tau5 = |beta1 - beta3|
    vsubsd  %xmm7, %xmm5, %xmm8
    vandpd  .LC_absmask(%rip), %xmm8, %xmm8 // tau5 -> xmm8

    // r_k = 1 + tau5/(beta_k + 1e-36)
    vmovsd  .LC_eps36(%rip), %xmm9
    vmovsd  .LC_one(%rip), %xmm10
    vaddsd  %xmm9, %xmm5, %xmm11
    vdivsd  %xmm11, %xmm8, %xmm11
    vaddsd  %xmm10, %xmm11, %xmm11          // r1
    vaddsd  %xmm9, %xmm6, %xmm12
    vdivsd  %xmm12, %xmm8, %xmm12
    vaddsd  %xmm10, %xmm12, %xmm12          // r2
    vaddsd  %xmm9, %xmm7, %xmm13
    vdivsd  %xmm13, %xmm8, %xmm13
    vaddsd  %xmm10, %xmm13, %xmm13          // r3

    //---- plus side ----
    // alpha+ = (0.1 r1, 0.6 r2, 0.3 r3)
    vmulsd  .LC_p1(%rip), %xmm11, %xmm5
    vmulsd  .LC_p6(%rip), %xmm12, %xmm6
    vmulsd  .LC_p3(%rip), %xmm13, %xmm7
    vaddsd  %xmm6, %xmm5, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm8
    vdivsd  %xmm8, %xmm5, %xmm5             // w+_1
    vdivsd  %xmm8, %xmm6, %xmm6             // w+_2
    vdivsd  %xmm8, %xmm7, %xmm7             // w+_3

    // P1 = 1/3 q_{-2} - 7/6 q_{-1} + 11/6 q_0
    vmulsd  .LC_1_3(%rip), %xmm0, %xmm9
    vmovsd  .LC_7_6(%rip), %xmm10
    vmulsd  %xmm1, %xmm10, %xmm10
    vsubsd  %xmm10, %xmm9, %xmm9
    vmovsd  .LC_11_6(%rip), %xmm10
    vmulsd  %xmm2, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9            // P1
    // P2 = -1/6 q_{-1} + 5/6 q_0 + 1/3 q_{+1}
    vmulsd  .LC_5_6(%rip), %xmm2, %xmm10
    vmovsd  .LC_1_6(%rip), %xmm14
    vmulsd  %xmm1, %xmm14, %xmm14
    vsubsd  %xmm14, %xmm10, %xmm10
    vmovsd  .LC_1_3(%rip), %xmm14
    vmulsd  %xmm3, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm10, %xmm10          // P2
    // P3 = 1/3 q_0 + 5/6 q_{+1} - 1/6 q_{+2}
    vmulsd  .LC_1_3(%rip), %xmm2, %xmm15
    vmovsd  .LC_5_6(%rip), %xmm14
    vmulsd  %xmm3, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm15, %xmm15
    vmovsd  .LC_1_6(%rip), %xmm14
    vmulsd  %xmm4, %xmm14, %xmm14
    vsubsd  %xmm14, %xmm15, %xmm15          // P3

    vmulsd  %xmm5, %xmm9, %xmm9
    vmulsd  %xmm6, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm7, %xmm15, %xmm15
    vaddsd  %xmm15, %xmm9, %xmm9            // sum w+_k P_k

    // flattening: f*value + (1-f)*q_0
    vmovsd  OFF_FLAT(%rbp), %xmm14
    vmulsd  %xmm14, %xmm9, %xmm9
    vmovsd  .LC_one(%rip), %xmm15
    vsubsd  %xmm14, %xmm15, %xmm15
    vmulsd  %xmm2, %xmm15, %xmm15
    vaddsd  %xmm15, %xmm9, %xmm9
    vmovsd  %xmm9, OFF_QP(%rbp,%r12,8)

    //---- minus side ----
    // alpha- = (0.3 r1, 0.6 r2, 0.1 r3)
    vmulsd  .LC_p3(%rip), %xmm11, %xmm5
    vmulsd  .LC_p6(%rip), %xmm12, %xmm6
    vmulsd  .LC_p1(%rip), %xmm13, %xmm7
    vaddsd  %xmm6, %xmm5, %xmm8
    vaddsd  %xmm7, %xmm8, %xmm8
    vdivsd  %xmm8, %xmm5, %xmm5             // w-_1
    vdivsd  %xmm8, %xmm6, %xmm6             // w-_2
    vdivsd  %xmm8, %xmm7, %xmm7             // w-_3

    // M1 = -1/6 q_{-2} + 5/6 q_{-1} + 1/3 q_0
    vmulsd  .LC_5_6(%rip), %xmm1, %xmm9
    vmovsd  .LC_1_6(%rip), %xmm10
    vmulsd  %xmm0, %xmm10, %xmm10
    vsubsd  %xmm10, %xmm9, %xmm9
    vmovsd  .LC_1_3(%rip), %xmm10
    vmulsd  %xmm2, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9            // M1
    // M2 = 1/3 q_{-1} + 5/6 q_0 - 1/6 q_{+1}
    vmulsd  .LC_1_3(%rip), %xmm1, %xmm10
    vmovsd  .LC_5_6(%rip), %xmm14
    vmulsd  %xmm2, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm10, %xmm10
    vmovsd  .LC_1_6(%rip), %xmm14
    vmulsd  %xmm3, %xmm14, %xmm14
    vsubsd  %xmm14, %xmm10, %xmm10          // M2
    // M3 = 11/6 q_0 - 7/6 q_{+1} + 1/3 q_{+2}
    vmulsd  .LC_11_6(%rip), %xmm2, %xmm15
    vmovsd  .LC_7_6(%rip), %xmm14
    vmulsd  %xmm3, %xmm14, %xmm14
    vsubsd  %xmm14, %xmm15, %xmm15
    vmovsd  .LC_1_3(%rip), %xmm14
    vmulsd  %xmm4, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm15, %xmm15          // M3

    vmulsd  %xmm5, %xmm9, %xmm9
    vmulsd  %xmm6, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm7, %xmm15, %xmm15
    vaddsd  %xmm15, %xmm9, %xmm9            // sum w-_k M_k

    vmovsd  OFF_FLAT(%rbp), %xmm14
    vmulsd  %xmm14, %xmm9, %xmm9
    vmovsd  .LC_one(%rip), %xmm15
    vsubsd  %xmm14, %xmm15, %xmm15
    vmulsd  %xmm2, %xmm15, %xmm15
    vaddsd  %xmm15, %xmm9, %xmm9
    vmovsd  %xmm9, OFF_QM(%rbp,%r12,8)

    //---- monotonicity: if (q+ - q0)(q0 - q-) <= 0 both become q0 ----
    vmovsd  OFF_QP(%rbp,%r12,8), %xmm5
    vmovsd  OFF_QM(%rbp,%r12,8), %xmm6
    vsubsd  %xmm2, %xmm5, %xmm7             // q+ - q0
    vsubsd  %xmm6, %xmm2, %xmm8             // q0 - q-
    vmulsd  %xmm8, %xmm7, %xmm7
    vxorpd  %xmm9, %xmm9, %xmm9
    vcomisd %xmm9, %xmm7
    ja      .Lmono_ok
    vmovsd  %xmm2, OFF_QP(%rbp,%r12,8)
    vmovsd  %xmm2, OFF_QM(%rbp,%r12,8)
.Lmono_ok:

    incq    %r12
    cmpq    $7, %r12
    jb      .Lvar_loop

    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size ni_faceflux, .-ni_faceflux

//==========================================================
    .section .rodata
    .align 32
.LC_absmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.LC_half:       .double 0.5
.LC_one:        .double 1.0
.LC_three:      .double 3.0
.LC_four:       .double 4.0
.LC_quarter:    .double 0.25
.LC_13_12:      .double 1.08333333333333333333333333333333
.LC_1_3:        .double 0.333333333333333333333333333333333
.LC_1_6:        .double 0.166666666666666666666666666666667
.LC_5_6:        .double 0.833333333333333333333333333333333
.LC_7_6:        .double 1.16666666666666666666666666666667
.LC_11_6:       .double 1.83333333333333333333333333333333
.LC_p1:         .double 0.1
.LC_p3:         .double 0.3
.LC_p6:         .double 0.6
.LC_p75:        .double 0.75
.LC_p85:        .double 0.85
.LC_inv010:     .double 10.0
.LC_inv050:     .double 2.0
.LC_eta:        .double 1e-99
.LC_eps36:      .double 1e-36
