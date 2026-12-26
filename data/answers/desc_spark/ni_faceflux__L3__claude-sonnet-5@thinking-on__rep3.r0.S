/* ni_faceflux - x86-64 SysV, AT&T syntax                               */
/* void ni_faceflux(long n, const double *q, const long *shock,        */
/*                  long hybrid, double tiny, double smalldens,        */
/*                  double smallpres, double cvisc, double *flux)      */

    .text
    .globl ni_faceflux
    .type ni_faceflux, @function

/* ---- fixed frame slots (relative to %rbp) ---- */
.equ TINY_OFF,       -48
.equ SMALLDENS_OFF,  -56
.equ SMALLPRES_OFF,  -64
.equ CVISC_OFF,      -72
.equ M_OFF,          -80
.equ FLATBASE_OFF,   -88
.equ LEFTBASE_OFF,   -96
.equ RIGHTBASE_OFF,  -104
.equ SCRATCH_OFF,    -112

/* ---- Phase B scratch slots ---- */
.equ S_B1,    SCRATCH_OFF
.equ S_B2,    SCRATCH_OFF-8
.equ S_B3,    SCRATCH_OFF-16
.equ S_TAU,   SCRATCH_OFF-24
.equ S_C1,    SCRATCH_OFF-32
.equ S_C2,    SCRATCH_OFF-40
.equ S_C3,    SCRATCH_OFF-48
.equ S_R1,    SCRATCH_OFF-56
.equ S_R2,    SCRATCH_OFF-64
.equ S_R3,    SCRATCH_OFF-72
.equ S_RRAW,  SCRATCH_OFF-80
.equ S_L1,    SCRATCH_OFF-88
.equ S_L2,    SCRATCH_OFF-96
.equ S_L3,    SCRATCH_OFF-104
.equ S_LRAW,  SCRATCH_OFF-112
.equ S_RIGHT, SCRATCH_OFF-120
.equ S_LEFT,  SCRATCH_OFF-128

/* ---- Phase C scratch slots (reuse same region after Phase B) ---- */
.equ S_CSL0,   SCRATCH_OFF
.equ S_CSL1,   SCRATCH_OFF-8
.equ S_CSL2,   SCRATCH_OFF-16
.equ S_CSL3,   SCRATCH_OFF-24
.equ S_CSL4,   SCRATCH_OFF-32
.equ S_FLUXL0, SCRATCH_OFF-40
.equ S_FLUXL1, SCRATCH_OFF-48
.equ S_FLUXL2, SCRATCH_OFF-56
.equ S_FLUXL3, SCRATCH_OFF-64
.equ S_FLUXL4, SCRATCH_OFF-72
.equ S_SOUNDL, SCRATCH_OFF-80
.equ S_UL,     SCRATCH_OFF-88
.equ S_RHOL2,  SCRATCH_OFF-96
.equ S_PL,     SCRATCH_OFF-104
.equ S_VL,     SCRATCH_OFF-112
.equ S_WL,     SCRATCH_OFF-120
.equ S_CSR0,   SCRATCH_OFF-128
.equ S_CSR1,   SCRATCH_OFF-136
.equ S_CSR2,   SCRATCH_OFF-144
.equ S_CSR3,   SCRATCH_OFF-152
.equ S_CSR4,   SCRATCH_OFF-160
.equ S_FLUXR0, SCRATCH_OFF-168
.equ S_FLUXR1, SCRATCH_OFF-176
.equ S_FLUXR2, SCRATCH_OFF-184
.equ S_FLUXR3, SCRATCH_OFF-192
.equ S_FLUXR4, SCRATCH_OFF-200
.equ S_SOUNDR, SCRATCH_OFF-208
.equ S_UR,     SCRATCH_OFF-216
.equ S_RHOR2,  SCRATCH_OFF-224
.equ S_PR,     SCRATCH_OFF-232
.equ S_VR,     SCRATCH_OFF-240
.equ S_WR,     SCRATCH_OFF-248
.equ S_SL,     SCRATCH_OFF-256
.equ S_SR,     SCRATCH_OFF-264
.equ S_ML,     SCRATCH_OFF-272
.equ S_MR,     SCRATCH_OFF-280
.equ S_QS,     SCRATCH_OFF-288
.equ S_PS,     SCRATCH_OFF-296

ni_faceflux:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $480, %rsp

    movsd %xmm0, TINY_OFF(%rbp)
    movsd %xmm1, SMALLDENS_OFF(%rbp)
    movsd %xmm2, SMALLPRES_OFF(%rbp)
    movsd %xmm3, CVISC_OFF(%rbp)

    mov %rdi, %r12          # n
    mov %rsi, %r13          # q
    mov %rdx, %r14          # shock
    mov %rcx, %rbx          # hybrid
    mov %r8,  %r15          # flux

    lea 2(%r12), %rax
    mov %rax, M_OFF(%rbp)   # m = n+2

    imul $120, %rax
    add  $15, %rax
    and  $-16, %rax
    sub  %rax, %rsp
    mov  %rsp, %r10
    mov  %r10, FLATBASE_OFF(%rbp)

    mov M_OFF(%rbp), %rax
    lea (%r10,%rax,8), %rcx
    mov %rcx, LEFTBASE_OFF(%rbp)
    mov %rax, %rdx
    imul $56, %rdx
    add  %rcx, %rdx
    mov  %rdx, RIGHTBASE_OFF(%rbp)

    /* =========================================================
       Phase A: flattening coefficients for cells -1..n
       ========================================================= */
    xor %rax, %rax
.Lflat_loop:
    cmp M_OFF(%rbp), %rax
    jge .Lflat_done

    lea 2(%rax), %rdx
    imul $56, %rdx
    add  %r13, %rdx          # rdx = qc

    movsd -80(%rdx), %xmm0   # P(c-2)
    movsd -24(%rdx), %xmm1   # P(c-1)
    movsd  32(%rdx), %xmm2   # P(c)
    movsd  88(%rdx), %xmm3   # P(c+1)
    movsd 144(%rdx), %xmm4   # P(c+2)

    movsd %xmm3, %xmm5
    subsd %xmm1, %xmm5
    andpd absmask(%rip), %xmm5      # d

    movsd %xmm4, %xmm6
    subsd %xmm0, %xmm6
    andpd absmask(%rip), %xmm6
    movsd c1e99(%rip), %xmm7
    maxsd %xmm7, %xmm6              # denom

    movsd %xmm5, %xmm8
    divsd %xmm6, %xmm8              # b

    movsd 40(%rdx), %xmm9
    mulsd %xmm2, %xmm9               # gamma*P(c)
    movsd %xmm5, %xmm10
    divsd %xmm9, %xmm10               # z

    movsd 8(%rdx), %xmm11    # u(c)
    movsd 64(%rdx), %xmm12   # u(c+1)
    comisd %xmm11, %xmm12
    jb .Lflat_branch
    movsd one(%rip), %xmm13
    jmp .Lflat_store
.Lflat_branch:
    movsd c085(%rip), %xmm13
    subsd %xmm8, %xmm13
    mulsd c10(%rip), %xmm13
    movsd zero(%rip), %xmm14
    maxsd %xmm14, %xmm13
    movsd one(%rip), %xmm14
    minsd %xmm14, %xmm13

    movsd c075(%rip), %xmm14
    subsd %xmm10, %xmm14
    mulsd c2(%rip), %xmm14
    movsd one(%rip), %xmm9
    minsd %xmm9, %xmm14

    maxsd %xmm14, %xmm13
    movsd one(%rip), %xmm9
    minsd %xmm9, %xmm13
.Lflat_store:
    mov FLATBASE_OFF(%rbp), %r10
    movsd %xmm13, (%r10,%rax,8)
    inc %rax
    jmp .Lflat_loop
.Lflat_done:

    /* =========================================================
       Phase B: WENO reconstruction for cells -1..n, vars 0..6
       ========================================================= */
    xor %rax, %rax
.Lrecon_loop:
    cmp M_OFF(%rbp), %rax
    jge .Lrecon_done

    lea 2(%rax), %rdx
    imul $56, %rdx
    add  %r13, %rdx            # rdx = qc
    mov FLATBASE_OFF(%rbp), %r10
    movsd (%r10,%rax,8), %xmm15 # flat

    xor %r11, %r11
.Lvar_loop:
    cmp $7, %r11
    jge .Lvar_done
    lea (%rdx,%r11,8), %r9      # addr_base

    /* b1 */
    movsd -112(%r9), %xmm0
    movsd  -56(%r9), %xmm1
    movsd    0(%r9), %xmm2
    movsd %xmm1, %xmm3
    mulsd c2(%rip), %xmm3
    movsd %xmm0, %xmm4
    subsd %xmm3, %xmm4
    addsd %xmm2, %xmm4
    mulsd %xmm4, %xmm4
    mulsd c13_12(%rip), %xmm4
    movsd %xmm1, %xmm5
    mulsd c4(%rip), %xmm5
    movsd %xmm0, %xmm6
    subsd %xmm5, %xmm6
    movsd %xmm2, %xmm5
    mulsd c3(%rip), %xmm5
    addsd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    mulsd c025(%rip), %xmm6
    addsd %xmm6, %xmm4
    movsd %xmm4, S_B1(%rbp)

    /* b2 */
    movsd -56(%r9), %xmm0
    movsd   0(%r9), %xmm1
    movsd  56(%r9), %xmm2
    movsd %xmm1, %xmm3
    mulsd c2(%rip), %xmm3
    movsd %xmm0, %xmm4
    subsd %xmm3, %xmm4
    addsd %xmm2, %xmm4
    mulsd %xmm4, %xmm4
    mulsd c13_12(%rip), %xmm4
    movsd %xmm0, %xmm5
    subsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd c025(%rip), %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, S_B2(%rbp)

    /* b3 */
    movsd   0(%r9), %xmm0
    movsd  56(%r9), %xmm1
    movsd 112(%r9), %xmm2
    movsd %xmm1, %xmm3
    mulsd c2(%rip), %xmm3
    movsd %xmm0, %xmm4
    subsd %xmm3, %xmm4
    addsd %xmm2, %xmm4
    mulsd %xmm4, %xmm4
    mulsd c13_12(%rip), %xmm4
    movsd %xmm0, %xmm5
    mulsd c3(%rip), %xmm5
    movsd %xmm1, %xmm6
    mulsd c4(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd c025(%rip), %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, S_B3(%rbp)

    /* tau */
    movsd S_B1(%rbp), %xmm0
    movsd S_B3(%rbp), %xmm1
    subsd %xmm1, %xmm0
    andpd absmask(%rip), %xmm0
    movsd %xmm0, S_TAU(%rbp)

    /* c1,c2,c3 */
    movsd S_B1(%rbp), %xmm0
    addsd eps36(%rip), %xmm0
    movsd S_TAU(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd one(%rip), %xmm1
    movsd %xmm1, S_C1(%rbp)

    movsd S_B2(%rbp), %xmm0
    addsd eps36(%rip), %xmm0
    movsd S_TAU(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd one(%rip), %xmm1
    movsd %xmm1, S_C2(%rbp)

    movsd S_B3(%rbp), %xmm0
    addsd eps36(%rip), %xmm0
    movsd S_TAU(%rbp), %xmm1
    divsd %xmm0, %xmm1
    addsd one(%rip), %xmm1
    movsd %xmm1, S_C3(%rbp)

    /* r1,r2,r3 */
    movsd -112(%r9), %xmm0
    mulsd c2(%rip), %xmm0
    movsd -56(%r9), %xmm1
    mulsd c7(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd 0(%r9), %xmm1
    mulsd c11(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd c1_6(%rip), %xmm0
    movsd %xmm0, S_R1(%rbp)

    movsd 0(%r9), %xmm0
    mulsd c5(%rip), %xmm0
    movsd 56(%r9), %xmm1
    mulsd c2(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd -56(%r9), %xmm1
    subsd %xmm1, %xmm0
    mulsd c1_6(%rip), %xmm0
    movsd %xmm0, S_R2(%rbp)

    movsd 0(%r9), %xmm0
    mulsd c2(%rip), %xmm0
    movsd 56(%r9), %xmm1
    mulsd c5(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 112(%r9), %xmm1
    subsd %xmm1, %xmm0
    mulsd c1_6(%rip), %xmm0
    movsd %xmm0, S_R3(%rbp)

    /* right weights & rightraw */
    movsd S_C1(%rbp), %xmm0
    mulsd c0_1(%rip), %xmm0
    movsd S_C2(%rbp), %xmm1
    mulsd c0_6(%rip), %xmm1
    movsd S_C3(%rbp), %xmm2
    mulsd c0_3(%rip), %xmm2

    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3

    movsd %xmm0, %xmm4
    mulsd S_R1(%rbp), %xmm4
    movsd %xmm1, %xmm5
    mulsd S_R2(%rbp), %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm2, %xmm5
    mulsd S_R3(%rbp), %xmm5
    addsd %xmm5, %xmm4
    divsd %xmm3, %xmm4
    movsd %xmm4, S_RRAW(%rbp)

    /* l1,l2,l3 */
    movsd -56(%r9), %xmm0
    mulsd c5(%rip), %xmm0
    movsd 0(%r9), %xmm1
    mulsd c2(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd -112(%r9), %xmm1
    subsd %xmm1, %xmm0
    mulsd c1_6(%rip), %xmm0
    movsd %xmm0, S_L1(%rbp)

    movsd -56(%r9), %xmm0
    mulsd c2(%rip), %xmm0
    movsd 0(%r9), %xmm1
    mulsd c5(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 56(%r9), %xmm1
    subsd %xmm1, %xmm0
    mulsd c1_6(%rip), %xmm0
    movsd %xmm0, S_L2(%rbp)

    movsd 0(%r9), %xmm0
    mulsd c11(%rip), %xmm0
    movsd 56(%r9), %xmm1
    mulsd c7(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd 112(%r9), %xmm1
    mulsd c2(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd c1_6(%rip), %xmm0
    movsd %xmm0, S_L3(%rbp)

    /* left weights & leftraw */
    movsd S_C1(%rbp), %xmm0
    mulsd c0_3(%rip), %xmm0
    movsd S_C2(%rbp), %xmm1
    mulsd c0_6(%rip), %xmm1
    movsd S_C3(%rbp), %xmm2
    mulsd c0_1(%rip), %xmm2

    movsd %xmm0, %xmm3
    addsd %xmm1, %xmm3
    addsd %xmm2, %xmm3

    movsd %xmm0, %xmm4
    mulsd S_L1(%rbp), %xmm4
    movsd %xmm1, %xmm5
    mulsd S_L2(%rbp), %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm2, %xmm5
    mulsd S_L3(%rbp), %xmm5
    addsd %xmm5, %xmm4
    divsd %xmm3, %xmm4
    movsd %xmm4, S_LRAW(%rbp)

    /* mix with flat & s2 */
    movsd 0(%r9), %xmm6
    movsd S_RRAW(%rbp), %xmm1
    mulsd %xmm15, %xmm1
    movsd one(%rip), %xmm2
    subsd %xmm15, %xmm2
    movsd %xmm6, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    movsd %xmm1, S_RIGHT(%rbp)

    movsd S_LRAW(%rbp), %xmm1
    mulsd %xmm15, %xmm1
    movsd %xmm6, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    movsd %xmm1, S_LEFT(%rbp)

    /* monotonic fix */
    movsd S_RIGHT(%rbp), %xmm0
    movsd %xmm0, %xmm2
    subsd %xmm6, %xmm2
    movsd %xmm6, %xmm3
    movsd S_LEFT(%rbp), %xmm4
    subsd %xmm4, %xmm3
    mulsd %xmm3, %xmm2
    xorpd %xmm5, %xmm5
    comisd %xmm5, %xmm2
    ja .Lmono_ok
    movsd %xmm6, S_RIGHT(%rbp)
    movsd %xmm6, S_LEFT(%rbp)
.Lmono_ok:

    /* clamps for v==0 (density) and v==4 (pressure) */
    cmp $0, %r11
    jne .Lclamp_check4
    movsd S_RIGHT(%rbp), %xmm0
    maxsd SMALLDENS_OFF(%rbp), %xmm0
    movsd %xmm0, S_RIGHT(%rbp)
    movsd S_LEFT(%rbp), %xmm0
    maxsd SMALLDENS_OFF(%rbp), %xmm0
    movsd %xmm0, S_LEFT(%rbp)
    jmp .Lclamp_done
.Lclamp_check4:
    cmp $4, %r11
    jne .Lclamp_done
    movsd S_RIGHT(%rbp), %xmm0
    maxsd SMALLPRES_OFF(%rbp), %xmm0
    movsd %xmm0, S_RIGHT(%rbp)
    movsd S_LEFT(%rbp), %xmm0
    maxsd SMALLPRES_OFF(%rbp), %xmm0
    movsd %xmm0, S_LEFT(%rbp)
.Lclamp_done:

    mov %rax, %rcx
    imul $7, %rcx
    add %r11, %rcx
    mov LEFTBASE_OFF(%rbp), %r10
    movsd S_LEFT(%rbp), %xmm0
    movsd %xmm0, (%r10,%rcx,8)
    mov RIGHTBASE_OFF(%rbp), %r10
    movsd S_RIGHT(%rbp), %xmm0
    movsd %xmm0, (%r10,%rcx,8)

    inc %r11
    jmp .Lvar_loop
.Lvar_done:
    inc %rax
    jmp .Lrecon_loop
.Lrecon_done:

    /* =========================================================
       Phase C/D: Riemann flux + viscosity for faces 0..n
       ========================================================= */
    xor %rax, %rax
.Lface_loop:
    mov %r12, %rcx
    add $1, %rcx
    cmp %rcx, %rax
    jge .Lface_done

    mov RIGHTBASE_OFF(%rbp), %r11
    mov %rax, %r10
    imul $56, %r10
    add %r10, %r11              # L pointer

    mov LEFTBASE_OFF(%rbp), %rcx
    lea 1(%rax), %r10
    imul $56, %r10
    add %r10, %rcx               # R pointer

    mov %r15, %r8
    mov %rax, %r10
    imul $40, %r10
    add %r10, %r8                # faddr

    movsd (%r11), %xmm0
    movsd (%rcx), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%r11), %xmm1
    minsd %xmm1, %xmm0
    movsd 32(%rcx), %xmm1
    minsd %xmm1, %xmm0
    movsd TINY_OFF(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jb .Lface_zero_flux

    /* ---- L side ---- */
    movsd (%r11), %xmm0
    movsd 8(%r11), %xmm1
    movsd 16(%r11), %xmm2
    movsd 24(%r11), %xmm3
    movsd 32(%r11), %xmm4
    movsd 40(%r11), %xmm5
    movsd 48(%r11), %xmm6

    movsd %xmm0, S_CSL0(%rbp)
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, S_CSL1(%rbp)
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, S_CSL2(%rbp)
    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, S_CSL3(%rbp)

    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm3, %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm0, %xmm7
    mulsd half(%rip), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, S_CSL4(%rbp)

    movsd S_CSL0(%rbp), %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, S_FLUXL0(%rbp)
    movsd S_CSL1(%rbp), %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, S_FLUXL1(%rbp)
    movsd S_CSL2(%rbp), %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, S_FLUXL2(%rbp)
    movsd S_CSL3(%rbp), %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, S_FLUXL3(%rbp)
    movsd S_CSL4(%rbp), %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, S_FLUXL4(%rbp)

    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    divsd %xmm0, %xmm7
    sqrtsd %xmm7, %xmm7
    movsd %xmm7, S_SOUNDL(%rbp)
    movsd %xmm1, S_UL(%rbp)
    movsd %xmm0, S_RHOL2(%rbp)
    movsd %xmm4, S_PL(%rbp)
    movsd %xmm2, S_VL(%rbp)
    movsd %xmm3, S_WL(%rbp)

    /* ---- R side ---- */
    movsd (%rcx), %xmm0
    movsd 8(%rcx), %xmm1
    movsd 16(%rcx), %xmm2
    movsd 24(%rcx), %xmm3
    movsd 32(%rcx), %xmm4
    movsd 40(%rcx), %xmm5
    movsd 48(%rcx), %xmm6

    movsd %xmm0, S_CSR0(%rbp)
    movsd %xmm0, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, S_CSR1(%rbp)
    movsd %xmm0, %xmm7
    mulsd %xmm2, %xmm7
    movsd %xmm7, S_CSR2(%rbp)
    movsd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    movsd %xmm7, S_CSR3(%rbp)

    movsd %xmm1, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm2, %xmm8
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm3, %xmm8
    addsd %xmm8, %xmm7
    mulsd %xmm0, %xmm7
    mulsd half(%rip), %xmm7
    addsd %xmm6, %xmm7
    movsd %xmm7, S_CSR4(%rbp)

    movsd S_CSR0(%rbp), %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, S_FLUXR0(%rbp)
    movsd S_CSR1(%rbp), %xmm7
    mulsd %xmm1, %xmm7
    addsd %xmm4, %xmm7
    movsd %xmm7, S_FLUXR1(%rbp)
    movsd S_CSR2(%rbp), %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, S_FLUXR2(%rbp)
    movsd S_CSR3(%rbp), %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, S_FLUXR3(%rbp)
    movsd S_CSR4(%rbp), %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm1, %xmm7
    movsd %xmm7, S_FLUXR4(%rbp)

    movsd %xmm5, %xmm7
    mulsd %xmm4, %xmm7
    divsd %xmm0, %xmm7
    sqrtsd %xmm7, %xmm7
    movsd %xmm7, S_SOUNDR(%rbp)
    movsd %xmm1, S_UR(%rbp)
    movsd %xmm0, S_RHOR2(%rbp)
    movsd %xmm4, S_PR(%rbp)
    movsd %xmm2, S_VR(%rbp)
    movsd %xmm3, S_WR(%rbp)

    /* ---- SL,SR ---- */
    movsd S_UL(%rbp), %xmm0
    subsd S_SOUNDL(%rbp), %xmm0
    movsd S_UR(%rbp), %xmm1
    subsd S_SOUNDR(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, S_SL(%rbp)

    movsd S_UL(%rbp), %xmm0
    addsd S_SOUNDL(%rbp), %xmm0
    movsd S_UR(%rbp), %xmm1
    addsd S_SOUNDR(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, S_SR(%rbp)

    cmp $0, %rbx
    je .Lnot_hybrid

    mov %r14, %r9
    mov (%r9,%rax,8), %rdx
    test %rdx, %rdx
    jnz .Lhybrid_case
    mov 8(%r9,%rax,8), %rdx
    test %rdx, %rdx
    jnz .Lhybrid_case
    jmp .Lnot_hybrid

.Lhybrid_case:
    movsd S_SL(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lhy_left
    movsd S_SR(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lhy_right

    movsd S_SR(%rbp), %xmm10
    movsd S_SL(%rbp), %xmm11
    movsd %xmm10, %xmm12
    subsd %xmm11, %xmm12
    movsd %xmm10, %xmm13
    mulsd %xmm11, %xmm13

    movsd %xmm10, %xmm0
    mulsd S_FLUXL0(%rbp), %xmm0
    movsd %xmm11, %xmm1
    mulsd S_FLUXR0(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd S_CSR0(%rbp), %xmm2
    subsd S_CSL0(%rbp), %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, (%r8)

    movsd %xmm10, %xmm0
    mulsd S_FLUXL1(%rbp), %xmm0
    movsd %xmm11, %xmm1
    mulsd S_FLUXR1(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd S_CSR1(%rbp), %xmm2
    subsd S_CSL1(%rbp), %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, 8(%r8)

    movsd %xmm10, %xmm0
    mulsd S_FLUXL2(%rbp), %xmm0
    movsd %xmm11, %xmm1
    mulsd S_FLUXR2(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd S_CSR2(%rbp), %xmm2
    subsd S_CSL2(%rbp), %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, 16(%r8)

    movsd %xmm10, %xmm0
    mulsd S_FLUXL3(%rbp), %xmm0
    movsd %xmm11, %xmm1
    mulsd S_FLUXR3(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd S_CSR3(%rbp), %xmm2
    subsd S_CSL3(%rbp), %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, 24(%r8)

    movsd %xmm10, %xmm0
    mulsd S_FLUXL4(%rbp), %xmm0
    movsd %xmm11, %xmm1
    mulsd S_FLUXR4(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd S_CSR4(%rbp), %xmm2
    subsd S_CSL4(%rbp), %xmm2
    mulsd %xmm13, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm12, %xmm0
    movsd %xmm0, 32(%r8)
    jmp .Lriemann_done

.Lhy_left:
    movsd S_FLUXL0(%rbp), %xmm0
    movsd %xmm0, (%r8)
    movsd S_FLUXL1(%rbp), %xmm0
    movsd %xmm0, 8(%r8)
    movsd S_FLUXL2(%rbp), %xmm0
    movsd %xmm0, 16(%r8)
    movsd S_FLUXL3(%rbp), %xmm0
    movsd %xmm0, 24(%r8)
    movsd S_FLUXL4(%rbp), %xmm0
    movsd %xmm0, 32(%r8)
    jmp .Lriemann_done

.Lhy_right:
    movsd S_FLUXR0(%rbp), %xmm0
    movsd %xmm0, (%r8)
    movsd S_FLUXR1(%rbp), %xmm0
    movsd %xmm0, 8(%r8)
    movsd S_FLUXR2(%rbp), %xmm0
    movsd %xmm0, 16(%r8)
    movsd S_FLUXR3(%rbp), %xmm0
    movsd %xmm0, 24(%r8)
    movsd S_FLUXR4(%rbp), %xmm0
    movsd %xmm0, 32(%r8)
    jmp .Lriemann_done

.Lnot_hybrid:
    movsd S_SL(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lnh_left

    movsd S_SR(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lnh_right

    movsd S_SL(%rbp), %xmm0
    subsd S_UL(%rbp), %xmm0
    mulsd S_RHOL2(%rbp), %xmm0
    movsd %xmm0, S_ML(%rbp)

    movsd S_SR(%rbp), %xmm1
    subsd S_UR(%rbp), %xmm1
    mulsd S_RHOR2(%rbp), %xmm1
    movsd %xmm1, S_MR(%rbp)

    movsd %xmm1, %xmm2
    mulsd S_UR(%rbp), %xmm2
    movsd %xmm0, %xmm3
    mulsd S_UL(%rbp), %xmm3
    subsd %xmm3, %xmm2
    addsd S_PL(%rbp), %xmm2
    subsd S_PR(%rbp), %xmm2
    movsd %xmm1, %xmm4
    subsd %xmm0, %xmm4
    divsd %xmm4, %xmm2
    movsd %xmm2, S_QS(%rbp)

    movsd %xmm2, %xmm3
    subsd S_UL(%rbp), %xmm3
    mulsd %xmm0, %xmm3
    addsd S_PL(%rbp), %xmm3
    movsd %xmm3, S_PS(%rbp)

    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm2
    jae .Lstar_left
    jmp .Lstar_right

.Lnh_left:
    movsd S_FLUXL0(%rbp), %xmm0
    movsd %xmm0, (%r8)
    movsd S_FLUXL1(%rbp), %xmm0
    movsd %xmm0, 8(%r8)
    movsd S_FLUXL2(%rbp), %xmm0
    movsd %xmm0, 16(%r8)
    movsd S_FLUXL3(%rbp), %xmm0
    movsd %xmm0, 24(%r8)
    movsd S_FLUXL4(%rbp), %xmm0
    movsd %xmm0, 32(%r8)
    jmp .Lriemann_done

.Lnh_right:
    movsd S_FLUXR0(%rbp), %xmm0
    movsd %xmm0, (%r8)
    movsd S_FLUXR1(%rbp), %xmm0
    movsd %xmm0, 8(%r8)
    movsd S_FLUXR2(%rbp), %xmm0
    movsd %xmm0, 16(%r8)
    movsd S_FLUXR3(%rbp), %xmm0
    movsd %xmm0, 24(%r8)
    movsd S_FLUXR4(%rbp), %xmm0
    movsd %xmm0, 32(%r8)
    jmp .Lriemann_done

.Lstar_left:
    movsd S_SL(%rbp), %xmm0
    movsd S_UL(%rbp), %xmm1
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm0, %xmm3
    subsd S_QS(%rbp), %xmm3
    movsd S_RHOL2(%rbp), %xmm4
    movsd %xmm4, %xmm5
    mulsd %xmm2, %xmm5
    divsd %xmm3, %xmm5
    movsd %xmm5, %xmm6
    mulsd S_QS(%rbp), %xmm6
    movsd S_VL(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    movsd S_WL(%rbp), %xmm8
    mulsd %xmm5, %xmm8
    movsd S_CSL4(%rbp), %xmm9
    mulsd %xmm2, %xmm9
    movsd S_PS(%rbp), %xmm10
    mulsd S_QS(%rbp), %xmm10
    addsd %xmm10, %xmm9
    movsd S_PL(%rbp), %xmm10
    mulsd %xmm1, %xmm10
    subsd %xmm10, %xmm9
    divsd %xmm3, %xmm9

    movsd %xmm5, %xmm10
    subsd S_CSL0(%rbp), %xmm10
    mulsd %xmm0, %xmm10
    addsd S_FLUXL0(%rbp), %xmm10
    movsd %xmm10, (%r8)

    movsd %xmm6, %xmm10
    subsd S_CSL1(%rbp), %xmm10
    mulsd %xmm0, %xmm10
    addsd S_FLUXL1(%rbp), %xmm10
    movsd %xmm10, 8(%r8)

    movsd %xmm7, %xmm10
    subsd S_CSL2(%rbp), %xmm10
    mulsd %xmm0, %xmm10
    addsd S_FLUXL2(%rbp), %xmm10
    movsd %xmm10, 16(%r8)

    movsd %xmm8, %xmm10
    subsd S_CSL3(%rbp), %xmm10
    mulsd %xmm0, %xmm10
    addsd S_FLUXL3(%rbp), %xmm10
    movsd %xmm10, 24(%r8)

    movsd %xmm9, %xmm10
    subsd S_CSL4(%rbp), %xmm10
    mulsd %xmm0, %xmm10
    addsd S_FLUXL4(%rbp), %xmm10
    movsd %xmm10, 32(%r8)
    jmp .Lriemann_done

.Lstar_right:
    movsd S_SR(%rbp), %xmm0
    movsd S_UR(%rbp), %xmm1
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm0, %xmm3
    subsd S_QS(%rbp), %xmm3
    movsd S_RHOR2(%rbp), %xmm4
    movsd %xmm4, %xmm5
    mulsd %xmm2, %xmm5
    divsd %xmm3, %xmm5
    movsd %xmm5, %xmm6
    mulsd S_QS(%rbp), %xmm6
    movsd S_VR(%rbp), %xmm7
    mulsd %xmm5, %xmm7
    movsd S_WR(%rbp), %xmm8
    mulsd %xmm5, %xmm8
    movsd S_CSR4(%rbp), %xmm9
    mulsd %xmm2, %xmm9
    movsd S_PS(%rbp), %xmm10
    mulsd S_QS(%rbp), %xmm10
    addsd %xmm10, %xmm9
    movsd S_PR(%rbp), %xmm10
    mulsd %xmm1, %xmm10
    subsd %xmm10, %xmm9
    divsd %xmm3, %xmm9

    movsd %xmm5, %xmm10
    subsd S_CSR0(%rbp), %xmm10
    mulsd %xmm0, %xmm10
    addsd S_FLUXR0(%rbp), %xmm10
    movsd %xmm10, (%r8)

    movsd %xmm6, %xmm10
    subsd S_CSR1(%rbp), %xmm10
    mulsd %xmm0, %xmm10
    addsd S_FLUXR1(%rbp), %xmm10
    movsd %xmm10, 8(%r8)

    movsd %xmm7, %xmm10
    subsd S_CSR2(%rbp), %xmm10
    mulsd %xmm0, %xmm10
    addsd S_FLUXR2(%rbp), %xmm10
    movsd %xmm10, 16(%r8)

    movsd %xmm8, %xmm10
    subsd S_CSR3(%rbp), %xmm10
    mulsd %xmm0, %xmm10
    addsd S_FLUXR3(%rbp), %xmm10
    movsd %xmm10, 24(%r8)

    movsd %xmm9, %xmm10
    subsd S_CSR4(%rbp), %xmm10
    mulsd %xmm0, %xmm10
    addsd S_FLUXR4(%rbp), %xmm10
    movsd %xmm10, 32(%r8)
    jmp .Lriemann_done

.Lface_zero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r8)
    movsd %xmm0, 8(%r8)
    movsd %xmm0, 16(%r8)
    movsd %xmm0, 24(%r8)
    movsd %xmm0, 32(%r8)

.Lriemann_done:
    /* ---- viscosity ---- */
    lea 2(%rax), %r9
    imul $56, %r9
    add %r13, %r9              # qA

    lea 3(%rax), %r10
    imul $56, %r10
    add %r13, %r10              # qB

    movsd 8(%r9), %xmm0
    movsd 8(%r10), %xmm1
    subsd %xmm1, %xmm0
    xorpd %xmm2, %xmm2
    maxsd %xmm2, %xmm0
    mulsd CVISC_OFF(%rbp), %xmm0   # nu

    movsd (%r9), %xmm1
    movsd (%r10), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r8), %xmm1
    movsd %xmm1, (%r8)

    movsd (%r9), %xmm1
    movsd 8(%r9), %xmm3
    mulsd %xmm3, %xmm1
    movsd (%r10), %xmm2
    movsd 8(%r10), %xmm4
    mulsd %xmm4, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 8(%r8), %xmm1
    movsd %xmm1, 8(%r8)

    movsd (%r9), %xmm1
    movsd 16(%r9), %xmm3
    mulsd %xmm3, %xmm1
    movsd (%r10), %xmm2
    movsd 16(%r10), %xmm4
    mulsd %xmm4, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 16(%r8), %xmm1
    movsd %xmm1, 16(%r8)

    movsd (%r9), %xmm1
    movsd 24(%r9), %xmm3
    mulsd %xmm3, %xmm1
    movsd (%r10), %xmm2
    movsd 24(%r10), %xmm4
    mulsd %xmm4, %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 24(%r8), %xmm1
    movsd %xmm1, 24(%r8)

    movsd 8(%r9), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%r9), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm1
    movsd 24(%r9), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm1
    mulsd (%r9), %xmm1
    mulsd half(%rip), %xmm1
    addsd 48(%r9), %xmm1

    movsd 8(%r10), %xmm2
    mulsd %xmm2, %xmm2
    movsd 16(%r10), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd 24(%r10), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    mulsd (%r10), %xmm2
    mulsd half(%rip), %xmm2
    addsd 48(%r10), %xmm2

    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 32(%r8), %xmm1
    movsd %xmm1, 32(%r8)

    inc %rax
    jmp .Lface_loop
.Lface_done:

    lea -40(%rbp), %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .align 16
absmask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff

    .align 8
one:    .double 1.0
zero:   .double 0.0
half:   .double 0.5
c085:   .double 0.85
c075:   .double 0.75
c10:    .double 10.0
c2:     .double 2.0
c1e99:  .double 1e-99
c13_12: .double 1.083333333333333333
c025:   .double 0.25
c3:     .double 3.0
c4:     .double 4.0
c5:     .double 5.0
c7:     .double 7.0
c11:    .double 11.0
c1_6:   .double 0.166666666666666667
c0_1:   .double 0.1
c0_6:   .double 0.6
c0_3:   .double 0.3
eps36:  .double 1e-36
