/* ni_faceflux.S - x86-64 AT&T syntax, SysV ABI, scalar SSE2 */
.text
.globl ni_faceflux
.type ni_faceflux,@function

/* Frame layout (all relative to %rbp, which is set after push rbp; mov rsp,rbp) */
.equ ARG_N,        -8
.equ ARG_Q,        -16
.equ ARG_SHOCK,    -24
.equ ARG_HYBRID,   -32
.equ ARG_TINY,     -40
.equ ARG_SMALLD,   -48
.equ ARG_SMALLP,   -56
.equ ARG_CVISC,    -64
.equ ARG_FLUX,     -72
.equ VAR_F,        -80
.equ VAR_C,        -88
.equ VAR_XI,       -96
.equ VAR_S2,       -104
.equ VAR_FACEPTR,  -112
.equ VAR_TMP0,     -120

/* reconstructed right/left state for current c (7 doubles each) */
.equ RR_BASE,      -200   /* -200 .. -144 */
.equ RL_BASE,      -280   /* -280 .. -224 */

/* riemann scratch */
.equ RS_LBASE,     -400   /* 7 doubles: rho,u,v,w,p,cs,E  -400..-344 */
.equ RS_RBASE,     -480   /* -480..-424 */
.equ RS_FLBASE,    -560   /* 5 doubles -560..-520 */
.equ RS_FRBASE,    -620   /* 5 doubles -620..-580 */
.equ RS_SL,        -628
.equ RS_SR,        -636
.equ RS_MLMR,      -644
.equ RS_MR,        -652
.equ RS_QS,        -660
.equ RS_PS,        -668
.equ RS_STAR,      -720   /* 5 doubles -720..-680 */
.equ RS_SCRATCH,   -800   /* general scratch, up to 64 bytes -800..-736 */

.equ FRAME_SIZE, 1024

ni_faceflux:
    push %rbp
    movq %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $FRAME_SIZE, %rsp

    movq %rdi, ARG_N(%rbp)
    movq %rsi, ARG_Q(%rbp)
    movq %rdx, ARG_SHOCK(%rbp)
    movq %rcx, ARG_HYBRID(%rbp)
    movsd %xmm0, ARG_TINY(%rbp)
    movsd %xmm1, ARG_SMALLD(%rbp)
    movsd %xmm2, ARG_SMALLP(%rbp)
    movsd %xmm3, ARG_CVISC(%rbp)
    movq %r8,  ARG_FLUX(%rbp)

    movq $0, VAR_F(%rbp)

.Lface_loop:
    movq VAR_F(%rbp), %rax
    cmpq ARG_N(%rbp), %rax
    jg .Lend_faces

    movq %rax, %rbx
    decq %rbx
    movq %rbx, VAR_C(%rbp)
    call reconstruct_right_local

    movq VAR_F(%rbp), %rax
    movq %rax, VAR_C(%rbp)
    call reconstruct_left_local

    movq VAR_F(%rbp), %rax
    imulq $40, %rax
    addq ARG_FLUX(%rbp), %rax
    movq %rax, VAR_FACEPTR(%rbp)

    call riemann_local

    movsd ARG_CVISC(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lno_visc
    call viscosity_local
.Lno_visc:

    incq VAR_F(%rbp)
    jmp .Lface_loop

.Lend_faces:
    add $FRAME_SIZE, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

/* qptr_local: rax = cell index (relative to 0) -> returns pointer in rax
   Clobbers: rax only (uses no other GPRs) */
qptr_local:
    addq $3, %rax
    imulq $56, %rax
    addq ARG_Q(%rbp), %rax
    ret

/* flatten_local: VAR_C(%rbp) = cell c. Returns coefficient in xmm0.
   Clobbers xmm0-xmm15, rax. Preserves all other GPRs. */
flatten_local:
    push %rax

    movq VAR_C(%rbp), %rax
    decq %rax
    call qptr_local
    movsd 32(%rax), %xmm1
    movq VAR_C(%rbp), %rax
    incq %rax
    call qptr_local
    movsd 32(%rax), %xmm2
    movq VAR_C(%rbp), %rax
    subq $2, %rax
    call qptr_local
    movsd 32(%rax), %xmm3
    movq VAR_C(%rbp), %rax
    addq $2, %rax
    call qptr_local
    movsd 32(%rax), %xmm4
    movq VAR_C(%rbp), %rax
    call qptr_local
    movsd 32(%rax), %xmm5
    movsd 40(%rax), %xmm6

    movapd %xmm2, %xmm0
    subsd %xmm1, %xmm0
    andpd .Labsmask(%rip), %xmm0

    movapd %xmm4, %xmm1
    subsd %xmm3, %xmm1
    andpd .Labsmask(%rip), %xmm1
    movsd .Ltiny99(%rip), %xmm8
    maxsd %xmm8, %xmm1
    movapd %xmm0, %xmm9
    divsd %xmm1, %xmm9

    movapd %xmm6, %xmm10
    mulsd %xmm5, %xmm10
    movapd %xmm0, %xmm11
    divsd %xmm10, %xmm11

    movq VAR_C(%rbp), %rax
    incq %rax
    call qptr_local
    movsd 8(%rax), %xmm12

    movq VAR_C(%rbp), %rax
    call qptr_local
    movsd 8(%rax), %xmm7

    ucomisd %xmm7, %xmm12
    jae .Lflat_one

    movsd .Lc085(%rip), %xmm13
    subsd %xmm9, %xmm13
    mulsd .Linv010(%rip), %xmm13
    xorpd %xmm14, %xmm14
    maxsd %xmm14, %xmm13
    movsd .Lone(%rip), %xmm15
    minsd %xmm15, %xmm13

    movsd .Lc075(%rip), %xmm0
    subsd %xmm11, %xmm0
    mulsd .Linv050(%rip), %xmm0
    minsd %xmm15, %xmm0

    maxsd %xmm0, %xmm13
    minsd %xmm15, %xmm13
    movapd %xmm13, %xmm0
    jmp .Lflat_done
.Lflat_one:
    movsd .Lone(%rip), %xmm0
.Lflat_done:
    pop %rax
    ret

/* weno_local: inputs xmm0..xmm4 = s0..s4. Outputs right in xmm10, left in xmm11.
   Clobbers xmm0-xmm15, rax (uses stack scratch area; preserves GPRs otherwise) */
weno_local:
    sub $80, %rsp

    movapd %xmm0, %xmm5
    subsd %xmm1, %xmm5
    subsd %xmm1, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd .Lc1312(%rip), %xmm5

    movapd %xmm0, %xmm6
    movsd .Lfour(%rip), %xmm7
    mulsd %xmm1, %xmm7
    subsd %xmm7, %xmm6
    movsd .Lthree(%rip), %xmm7
    movapd %xmm2, %xmm8
    mulsd %xmm7, %xmm8
    addsd %xmm8, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lquarter(%rip), %xmm6
    addsd %xmm6, %xmm5

    movapd %xmm1, %xmm6
    subsd %xmm2, %xmm6
    subsd %xmm2, %xmm6
    addsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .Lc1312(%rip), %xmm6

    movapd %xmm1, %xmm7
    subsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    mulsd .Lquarter(%rip), %xmm7
    addsd %xmm7, %xmm6

    movapd %xmm2, %xmm7
    subsd %xmm3, %xmm7
    subsd %xmm3, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    mulsd .Lc1312(%rip), %xmm7

    movsd .Lthree(%rip), %xmm8
    movapd %xmm2, %xmm9
    mulsd %xmm8, %xmm9
    movsd .Lfour(%rip), %xmm8
    movapd %xmm3, %xmm12
    mulsd %xmm8, %xmm12
    subsd %xmm12, %xmm9
    addsd %xmm4, %xmm9
    mulsd %xmm9, %xmm9
    mulsd .Lquarter(%rip), %xmm9
    addsd %xmm9, %xmm7

    movapd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd .Labsmask(%rip), %xmm8

    movapd %xmm5, %xmm9
    addsd .Leps36(%rip), %xmm9
    movapd %xmm8, %xmm12
    divsd %xmm9, %xmm12
    addsd .Lone(%rip), %xmm12

    movapd %xmm6, %xmm9
    addsd .Leps36(%rip), %xmm9
    movapd %xmm8, %xmm13
    divsd %xmm9, %xmm13
    addsd .Lone(%rip), %xmm13

    movapd %xmm7, %xmm9
    addsd .Leps36(%rip), %xmm9
    movapd %xmm8, %xmm14
    divsd %xmm9, %xmm14
    addsd .Lone(%rip), %xmm14

    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movsd %xmm4, 32(%rsp)
    movsd %xmm12, 40(%rsp)
    movsd %xmm13, 48(%rsp)
    movsd %xmm14, 56(%rsp)

    movsd 0(%rsp), %xmm0
    mulsd .Ltwo(%rip), %xmm0
    movsd 8(%rsp), %xmm1
    mulsd .Lseven(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd 16(%rsp), %xmm2
    mulsd .Leleven(%rip), %xmm2
    addsd %xmm2, %xmm0
    mulsd .Lsixth(%rip), %xmm0

    movsd 8(%rsp), %xmm1
    movapd %xmm1, %xmm3
    xorpd .Lsignmask(%rip), %xmm3
    movsd 16(%rsp), %xmm2
    mulsd .Lfive(%rip), %xmm2
    addsd %xmm2, %xmm3
    movsd 24(%rsp), %xmm4
    mulsd .Ltwo(%rip), %xmm4
    addsd %xmm4, %xmm3
    mulsd .Lsixth(%rip), %xmm3

    movsd 16(%rsp), %xmm2
    mulsd .Ltwo(%rip), %xmm2
    movsd 24(%rsp), %xmm4
    mulsd .Lfive(%rip), %xmm4
    addsd %xmm4, %xmm2
    movsd 32(%rsp), %xmm6
    subsd %xmm6, %xmm2
    mulsd .Lsixth(%rip), %xmm2

    movsd 40(%rsp), %xmm4
    mulsd .Lp1(%rip), %xmm4
    movsd 48(%rsp), %xmm6
    mulsd .Lp6(%rip), %xmm6
    movsd 56(%rsp), %xmm7
    mulsd .Lp3(%rip), %xmm7
    movapd %xmm4, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    divsd %xmm8, %xmm4
    divsd %xmm8, %xmm6
    divsd %xmm8, %xmm7

    mulsd %xmm4, %xmm0
    mulsd %xmm6, %xmm3
    mulsd %xmm7, %xmm2
    addsd %xmm3, %xmm0
    addsd %xmm2, %xmm0
    movapd %xmm0, %xmm10

    movsd 0(%rsp), %xmm0
    xorpd .Lsignmask(%rip), %xmm0
    movsd 8(%rsp), %xmm1
    mulsd .Lfive(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 16(%rsp), %xmm2
    mulsd .Ltwo(%rip), %xmm2
    addsd %xmm2, %xmm0
    mulsd .Lsixth(%rip), %xmm0

    movsd 8(%rsp), %xmm1
    mulsd .Ltwo(%rip), %xmm1
    movsd 16(%rsp), %xmm2
    mulsd .Lfive(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rsp), %xmm3
    subsd %xmm3, %xmm1
    mulsd .Lsixth(%rip), %xmm1

    movsd 16(%rsp), %xmm2
    mulsd .Leleven(%rip), %xmm2
    movsd 24(%rsp), %xmm3
    mulsd .Lseven(%rip), %xmm3
    subsd %xmm3, %xmm2
    movsd 32(%rsp), %xmm4
    mulsd .Ltwo(%rip), %xmm4
    addsd %xmm4, %xmm2
    mulsd .Lsixth(%rip), %xmm2

    movsd 40(%rsp), %xmm4
    mulsd .Lp3(%rip), %xmm4
    movsd 48(%rsp), %xmm6
    mulsd .Lp6(%rip), %xmm6
    movsd 56(%rsp), %xmm7
    mulsd .Lp1(%rip), %xmm7
    movapd %xmm4, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8
    divsd %xmm8, %xmm4
    divsd %xmm8, %xmm6
    divsd %xmm8, %xmm7

    mulsd %xmm4, %xmm0
    mulsd %xmm6, %xmm1
    mulsd %xmm7, %xmm2
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movapd %xmm0, %xmm11

    add $80, %rsp
    ret

/* reconstruct_right_local: VAR_C(%rbp)=c. Fills RR_BASE with right-face state.
   Clobbers xmm*, rax, r12. Preserves other GPRs. */
reconstruct_right_local:
    push %rax
    push %r12

    call flatten_local
    movsd %xmm0, VAR_XI(%rbp)

    xorq %r12, %r12
.Lrr_varloop:
    cmpq $7, %r12
    jge .Lrr_done

    movq VAR_C(%rbp), %rax
    subq $2, %rax
    call qptr_local
    movsd (%rax,%r12,8), %xmm0
    movq VAR_C(%rbp), %rax
    decq %rax
    call qptr_local
    movsd (%rax,%r12,8), %xmm1
    movq VAR_C(%rbp), %rax
    call qptr_local
    movsd (%rax,%r12,8), %xmm2
    movq VAR_C(%rbp), %rax
    incq %rax
    call qptr_local
    movsd (%rax,%r12,8), %xmm3
    movq VAR_C(%rbp), %rax
    addq $2, %rax
    call qptr_local
    movsd (%rax,%r12,8), %xmm4

    movsd %xmm2, VAR_S2(%rbp)
    call weno_local
    movsd VAR_XI(%rbp), %xmm5
    movsd VAR_S2(%rbp), %xmm6
    movapd %xmm10, %xmm7
    mulsd %xmm5, %xmm7
    movsd .Lone(%rip), %xmm8
    subsd %xmm5, %xmm8
    movsd %xmm8, VAR_TMP0(%rbp)
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm7

    movapd %xmm11, %xmm9
    mulsd %xmm5, %xmm9
    movsd VAR_TMP0(%rbp), %xmm12
    mulsd %xmm6, %xmm12
    addsd %xmm12, %xmm9

    movapd %xmm7, %xmm13
    subsd %xmm6, %xmm13
    movapd %xmm6, %xmm14
    subsd %xmm9, %xmm14
    mulsd %xmm14, %xmm13

    xorpd %xmm0, %xmm0
    ucomisd %xmm13, %xmm0
    jae .Lrr_reset
    jmp .Lrr_noreset
.Lrr_reset:
    movapd %xmm6, %xmm7
.Lrr_noreset:

    cmpq $0, %r12
    jne .Lrr_notdens
    movsd ARG_SMALLD(%rbp), %xmm1
    maxsd %xmm1, %xmm7
.Lrr_notdens:
    cmpq $4, %r12
    jne .Lrr_notpres
    movsd ARG_SMALLP(%rbp), %xmm1
    maxsd %xmm1, %xmm7
.Lrr_notpres:

    movsd %xmm7, RR_BASE(%rbp,%r12,8)

    incq %r12
    jmp .Lrr_varloop

.Lrr_done:
    pop %r12
    pop %rax
    ret

/* reconstruct_left_local: VAR_C(%rbp)=c. Fills RR_BASE with right state and
   RL_BASE with left-face state (both for same cell).
   Clobbers xmm*, rax, r12. Preserves other GPRs. */
reconstruct_left_local:
    push %rax
    push %r12

    call flatten_local
    movsd %xmm0, VAR_XI(%rbp)

    xorq %r12, %r12
.Lrl_varloop:
    cmpq $7, %r12
    jge .Lrl_done

    movq VAR_C(%rbp), %rax
    subq $2, %rax
    call qptr_local
    movsd (%rax,%r12,8), %xmm0
    movq VAR_C(%rbp), %rax
    decq %rax
    call qptr_local
    movsd (%rax,%r12,8), %xmm1
    movq VAR_C(%rbp), %rax
    call qptr_local
    movsd (%rax,%r12,8), %xmm2
    movq VAR_C(%rbp), %rax
    incq %rax
    call qptr_local
    movsd (%rax,%r12,8), %xmm3
    movq VAR_C(%rbp), %rax
    addq $2, %rax
    call qptr_local
    movsd (%rax,%r12,8), %xmm4

    movsd %xmm2, VAR_S2(%rbp)
    call weno_local
    movsd VAR_XI(%rbp), %xmm5
    movsd VAR_S2(%rbp), %xmm6

    movapd %xmm10, %xmm7
    mulsd %xmm5, %xmm7
    movsd .Lone(%rip), %xmm8
    subsd %xmm5, %xmm8
    movapd %xmm8, %xmm9
    mulsd %xmm6, %xmm9
    addsd %xmm9, %xmm7

    movapd %xmm11, %xmm12
    mulsd %xmm5, %xmm12
    mulsd %xmm6, %xmm8
    addsd %xmm8, %xmm12

    movapd %xmm7, %xmm13
    subsd %xmm6, %xmm13
    movapd %xmm6, %xmm14
    subsd %xmm12, %xmm14
    mulsd %xmm14, %xmm13

    xorpd %xmm0, %xmm0
    ucomisd %xmm13, %xmm0
    jae .Lrl_reset
    jmp .Lrl_noreset
.Lrl_reset:
    movapd %xmm6, %xmm7
    movapd %xmm6, %xmm12
.Lrl_noreset:

    cmpq $0, %r12
    jne .Lrl_notdens
    movsd ARG_SMALLD(%rbp), %xmm1
    maxsd %xmm1, %xmm7
    maxsd %xmm1, %xmm12
.Lrl_notdens:
    cmpq $4, %r12
    jne .Lrl_notpres
    movsd ARG_SMALLP(%rbp), %xmm1
    maxsd %xmm1, %xmm7
    maxsd %xmm1, %xmm12
.Lrl_notpres:

    movsd %xmm7, RR_BASE(%rbp,%r12,8)
    movsd %xmm12, RL_BASE(%rbp,%r12,8)

    incq %r12
    jmp .Lrl_varloop

.Lrl_done:
    pop %r12
    pop %rax
    ret

/* riemann_local: uses RR_BASE (left state, right-face of cell f-1),
   RL_BASE (right state, left-face of cell f). VAR_FACEPTR = output ptr.
   Clobbers xmm*, rax, r9, r12. Preserves other GPRs. */
riemann_local:
    push %rax
    push %r9
    push %r12

    movsd RR_BASE(%rbp), %xmm0
    movsd RL_BASE(%rbp), %xmm1
    movsd RR_BASE+32(%rbp), %xmm2
    movsd RL_BASE+32(%rbp), %xmm3
    minsd %xmm1, %xmm0
    minsd %xmm3, %xmm2
    minsd %xmm2, %xmm0
    movsd ARG_TINY(%rbp), %xmm4
    ucomisd %xmm4, %xmm0
    jae .Lriemann_compute

    movq VAR_FACEPTR(%rbp), %r9
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r9)
    movsd %xmm0, 8(%r9)
    movsd %xmm0, 16(%r9)
    movsd %xmm0, 24(%r9)
    movsd %xmm0, 32(%r9)
    jmp .Lriemann_end

.Lriemann_compute:
    movsd RR_BASE(%rbp), %xmm0
    movsd RR_BASE+8(%rbp), %xmm1
    movsd RR_BASE+16(%rbp), %xmm2
    movsd RR_BASE+24(%rbp), %xmm3
    movsd RR_BASE+32(%rbp), %xmm4
    movsd RR_BASE+48(%rbp), %xmm6

    movsd RR_BASE+40(%rbp), %xmm5
    mulsd %xmm4, %xmm5
    divsd %xmm0, %xmm5
    sqrtsd %xmm5, %xmm7

    movapd %xmm1, %xmm8
    mulsd %xmm8, %xmm8
    movapd %xmm2, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    movapd %xmm3, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm0, %xmm8
    mulsd .Lhalf(%rip), %xmm8
    addsd %xmm6, %xmm8

    movsd %xmm0, RS_LBASE(%rbp)
    movsd %xmm1, RS_LBASE+8(%rbp)
    movsd %xmm2, RS_LBASE+16(%rbp)
    movsd %xmm3, RS_LBASE+24(%rbp)
    movsd %xmm4, RS_LBASE+32(%rbp)
    movsd %xmm7, RS_LBASE+40(%rbp)
    movsd %xmm8, RS_LBASE+48(%rbp)

    movapd %xmm0, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm9, RS_FLBASE(%rbp)

    movapd %xmm0, %xmm10
    mulsd %xmm1, %xmm10
    mulsd %xmm1, %xmm10
    addsd %xmm4, %xmm10
    movsd %xmm10, RS_FLBASE+8(%rbp)

    movapd %xmm0, %xmm11
    mulsd %xmm2, %xmm11
    mulsd %xmm1, %xmm11
    movsd %xmm11, RS_FLBASE+16(%rbp)

    movapd %xmm0, %xmm12
    mulsd %xmm3, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, RS_FLBASE+24(%rbp)

    movapd %xmm8, %xmm13
    addsd %xmm4, %xmm13
    mulsd %xmm1, %xmm13
    movsd %xmm13, RS_FLBASE+32(%rbp)

    movsd RL_BASE(%rbp), %xmm0
    movsd RL_BASE+8(%rbp), %xmm1
    movsd RL_BASE+16(%rbp), %xmm2
    movsd RL_BASE+24(%rbp), %xmm3
    movsd RL_BASE+32(%rbp), %xmm4
    movsd RL_BASE+48(%rbp), %xmm6

    movsd RL_BASE+40(%rbp), %xmm5
    mulsd %xmm4, %xmm5
    divsd %xmm0, %xmm5
    sqrtsd %xmm5, %xmm7

    movapd %xmm1, %xmm8
    mulsd %xmm8, %xmm8
    movapd %xmm2, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    movapd %xmm3, %xmm9
    mulsd %xmm9, %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm0, %xmm8
    mulsd .Lhalf(%rip), %xmm8
    addsd %xmm6, %xmm8

    movsd %xmm0, RS_RBASE(%rbp)
    movsd %xmm1, RS_RBASE+8(%rbp)
    movsd %xmm2, RS_RBASE+16(%rbp)
    movsd %xmm3, RS_RBASE+24(%rbp)
    movsd %xmm4, RS_RBASE+32(%rbp)
    movsd %xmm7, RS_RBASE+40(%rbp)
    movsd %xmm8, RS_RBASE+48(%rbp)

    movapd %xmm0, %xmm9
    mulsd %xmm1, %xmm9
    movsd %xmm9, RS_FRBASE(%rbp)

    movapd %xmm0, %xmm10
    mulsd %xmm1, %xmm10
    mulsd %xmm1, %xmm10
    addsd %xmm4, %xmm10
    movsd %xmm10, RS_FRBASE+8(%rbp)

    movapd %xmm0, %xmm11
    mulsd %xmm2, %xmm11
    mulsd %xmm1, %xmm11
    movsd %xmm11, RS_FRBASE+16(%rbp)

    movapd %xmm0, %xmm12
    mulsd %xmm3, %xmm12
    mulsd %xmm1, %xmm12
    movsd %xmm12, RS_FRBASE+24(%rbp)

    movapd %xmm8, %xmm13
    addsd %xmm4, %xmm13
    mulsd %xmm1, %xmm13
    movsd %xmm13, RS_FRBASE+32(%rbp)

    movsd RS_LBASE+8(%rbp), %xmm0
    movsd RS_LBASE+40(%rbp), %xmm1
    movapd %xmm0, %xmm2
    subsd %xmm1, %xmm2
    movapd %xmm0, %xmm3
    addsd %xmm1, %xmm3

    movsd RS_RBASE+8(%rbp), %xmm4
    movsd RS_RBASE+40(%rbp), %xmm5
    movapd %xmm4, %xmm6
    subsd %xmm5, %xmm6
    movapd %xmm4, %xmm7
    addsd %xmm5, %xmm7

    minsd %xmm6, %xmm2
    maxsd %xmm7, %xmm3
    movsd %xmm2, RS_SL(%rbp)
    movsd %xmm3, RS_SR(%rbp)

    movq ARG_HYBRID(%rbp), %rax
    testq %rax, %rax
    je .Lriemann_hllc

    movq VAR_F(%rbp), %rax
    movq ARG_SHOCK(%rbp), %r9
    movq (%r9,%rax,8), %rax
    movq VAR_F(%rbp), %r12
    leaq 1(%r12), %r12
    movq (%r9,%r12,8), %r12
    orq %r12, %rax
    testq %rax, %rax
    je .Lriemann_hllc

    movsd RS_SL(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja .Lriemann_useL
    movsd RS_SR(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jb .Lriemann_useR

    xorq %r12, %r12
.Lhll_loop:
    cmpq $5, %r12
    jge .Lriemann_end

    movsd RS_SL(%rbp), %xmm0
    movsd RS_SR(%rbp), %xmm1

    movsd RS_FLBASE(%rbp,%r12,8), %xmm2
    movsd RS_FRBASE(%rbp,%r12,8), %xmm3

    cmpq $0, %r12
    jne .Lhll_not0
    movsd RS_LBASE(%rbp), %xmm4
    movsd RS_RBASE(%rbp), %xmm5
    jmp .Lhll_have_u
.Lhll_not0:
    cmpq $1, %r12
    jne .Lhll_not1
    movsd RS_LBASE(%rbp), %xmm4
    mulsd RS_LBASE+8(%rbp), %xmm4
    movsd RS_RBASE(%rbp), %xmm5
    mulsd RS_RBASE+8(%rbp), %xmm5
    jmp .Lhll_have_u
.Lhll_not1:
    cmpq $2, %r12
    jne .Lhll_not2
    movsd RS_LBASE(%rbp), %xmm4
    mulsd RS_LBASE+16(%rbp), %xmm4
    movsd RS_RBASE(%rbp), %xmm5
    mulsd RS_RBASE+16(%rbp), %xmm5
    jmp .Lhll_have_u
.Lhll_not2:
    cmpq $3, %r12
    jne .Lhll_not3
    movsd RS_LBASE(%rbp), %xmm4
    mulsd RS_LBASE+24(%rbp), %xmm4
    movsd RS_RBASE(%rbp), %xmm5
    mulsd RS_RBASE+24(%rbp), %xmm5
    jmp .Lhll_have_u
.Lhll_not3:
    movsd RS_LBASE+48(%rbp), %xmm4
    movsd RS_RBASE+48(%rbp), %xmm5
.Lhll_have_u:
    movapd %xmm1, %xmm6
    mulsd %xmm2, %xmm6
    movapd %xmm0, %xmm7
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    movapd %xmm1, %xmm8
    mulsd %xmm0, %xmm8
    movapd %xmm5, %xmm9
    subsd %xmm4, %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm6
    movapd %xmm1, %xmm10
    subsd %xmm0, %xmm10
    divsd %xmm10, %xmm6

    movq VAR_FACEPTR(%rbp), %r9
    movsd %xmm6, (%r9,%r12,8)

    incq %r12
    jmp .Lhll_loop

.Lriemann_useL:
    movq VAR_FACEPTR(%rbp), %r9
    movsd RS_FLBASE(%rbp), %xmm0
    movsd %xmm0, (%r9)
    movsd RS_FLBASE+8(%rbp), %xmm0
    movsd %xmm0, 8(%r9)
    movsd RS_FLBASE+16(%rbp), %xmm0
    movsd %xmm0, 16(%r9)
    movsd RS_FLBASE+24(%rbp), %xmm0
    movsd %xmm0, 24(%r9)
    movsd RS_FLBASE+32(%rbp), %xmm0
    movsd %xmm0, 32(%r9)
    jmp .Lriemann_end

.Lriemann_useR:
    movq VAR_FACEPTR(%rbp), %r9
    movsd RS_FRBASE(%rbp), %xmm0
    movsd %xmm0, (%r9)
    movsd RS_FRBASE+8(%rbp), %xmm0
    movsd %xmm0, 8(%r9)
    movsd RS_FRBASE+16(%rbp), %xmm0
    movsd %xmm0, 16(%r9)
    movsd RS_FRBASE+24(%rbp), %xmm0
    movsd %xmm0, 24(%r9)
    movsd RS_FRBASE+32(%rbp), %xmm0
    movsd %xmm0, 32(%r9)
    jmp .Lriemann_end

.Lriemann_hllc:
    movsd RS_SL(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae .Lriemann_useL
    movsd RS_SR(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jb .Lriemann_useR

    movsd RS_LBASE(%rbp), %xmm0
    movsd RS_SL(%rbp), %xmm1
    movsd RS_LBASE+8(%rbp), %xmm2
    movapd %xmm1, %xmm3
    subsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, RS_MLMR(%rbp)

    movsd RS_RBASE(%rbp), %xmm0
    movsd RS_SR(%rbp), %xmm1
    movsd RS_RBASE+8(%rbp), %xmm2
    movapd %xmm1, %xmm4
    subsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm4, RS_MR(%rbp)

    movsd RS_MR(%rbp), %xmm0
    movsd RS_RBASE+8(%rbp), %xmm1
    mulsd %xmm1, %xmm0
    movsd RS_MLMR(%rbp), %xmm2
    movsd RS_LBASE+8(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    subsd %xmm2, %xmm0
    movsd RS_LBASE+32(%rbp), %xmm4
    addsd %xmm4, %xmm0
    movsd RS_RBASE+32(%rbp), %xmm5
    subsd %xmm5, %xmm0
    movsd RS_MR(%rbp), %xmm6
    movsd RS_MLMR(%rbp), %xmm7
    subsd %xmm7, %xmm6
    divsd %xmm6, %xmm0
    movsd %xmm0, RS_QS(%rbp)

    movsd RS_MLMR(%rbp), %xmm1
    movsd RS_QS(%rbp), %xmm2
    movsd RS_LBASE+8(%rbp), %xmm3
    movapd %xmm2, %xmm4
    subsd %xmm3, %xmm4
    mulsd %xmm1, %xmm4
    addsd RS_LBASE+32(%rbp), %xmm4
    movsd %xmm4, RS_PS(%rbp)

    xorpd %xmm5, %xmm5
    ucomisd %xmm5, %xmm0
    ja .Lhllc_right

    movsd RS_SL(%rbp), %xmm0
    movsd RS_LBASE+8(%rbp), %xmm1
    movsd RS_LBASE(%rbp), %xmm2
    movsd RS_LBASE+16(%rbp), %xmm3
    movsd RS_LBASE+24(%rbp), %xmm4
    movsd RS_LBASE+48(%rbp), %xmm5
    movsd RS_FLBASE(%rbp), %xmm6
    movsd RS_FLBASE+8(%rbp), %xmm7
    movsd RS_FLBASE+16(%rbp), %xmm8
    movsd RS_FLBASE+24(%rbp), %xmm9
    movsd RS_FLBASE+32(%rbp), %xmm10
    jmp .Lhllc_compute

.Lhllc_right:
    movsd RS_SR(%rbp), %xmm0
    movsd RS_RBASE+8(%rbp), %xmm1
    movsd RS_RBASE(%rbp), %xmm2
    movsd RS_RBASE+16(%rbp), %xmm3
    movsd RS_RBASE+24(%rbp), %xmm4
    movsd RS_RBASE+48(%rbp), %xmm5
    movsd RS_FRBASE(%rbp), %xmm6
    movsd RS_FRBASE+8(%rbp), %xmm7
    movsd RS_FRBASE+16(%rbp), %xmm8
    movsd RS_FRBASE+24(%rbp), %xmm9
    movsd RS_FRBASE+32(%rbp), %xmm10

.Lhllc_compute:
    movapd %xmm0, %xmm11
    subsd %xmm1, %xmm11
    movsd RS_QS(%rbp), %xmm12
    movapd %xmm0, %xmm13
    subsd %xmm12, %xmm13

    movapd %xmm2, %xmm14
    mulsd %xmm11, %xmm14
    divsd %xmm13, %xmm14

    movapd %xmm14, %xmm15
    mulsd %xmm12, %xmm15

    movsd %xmm14, RS_STAR(%rbp)
    movsd %xmm15, RS_STAR+8(%rbp)

    movapd %xmm2, %xmm0
    mulsd %xmm3, %xmm0
    mulsd %xmm11, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, RS_STAR+16(%rbp)

    movapd %xmm2, %xmm1
    mulsd %xmm4, %xmm1
    mulsd %xmm11, %xmm1
    divsd %xmm13, %xmm1
    movsd %xmm1, RS_STAR+24(%rbp)

    movsd %xmm11, RS_SCRATCH(%rbp)
    movsd %xmm13, RS_SCRATCH+8(%rbp)

.Lhllc_energy_dispatch:
    xorpd %xmm2, %xmm2
    movsd RS_QS(%rbp), %xmm3
    ucomisd %xmm2, %xmm3
    ja .Lhllc_energy_right

    movsd RS_LBASE+48(%rbp), %xmm4
    movsd RS_LBASE+32(%rbp), %xmm5
    movsd RS_LBASE+8(%rbp), %xmm6
    jmp .Lhllc_energy_calc
.Lhllc_energy_right:
    movsd RS_RBASE+48(%rbp), %xmm4
    movsd RS_RBASE+32(%rbp), %xmm5
    movsd RS_RBASE+8(%rbp), %xmm6
.Lhllc_energy_calc:
    movsd RS_SCRATCH(%rbp), %xmm11
    movsd RS_SCRATCH+8(%rbp), %xmm13

    movapd %xmm4, %xmm7
    mulsd %xmm11, %xmm7
    movsd RS_PS(%rbp), %xmm8
    movsd RS_QS(%rbp), %xmm9
    mulsd %xmm9, %xmm8
    addsd %xmm8, %xmm7
    movapd %xmm5, %xmm10
    mulsd %xmm6, %xmm10
    subsd %xmm10, %xmm7
    divsd %xmm13, %xmm7
    movsd %xmm7, RS_STAR+32(%rbp)

    xorpd %xmm2, %xmm2
    movsd RS_QS(%rbp), %xmm3
    ucomisd %xmm2, %xmm3
    ja .Lhllc_final_right

    movsd RS_FLBASE(%rbp), %xmm0
    movsd RS_FLBASE+8(%rbp), %xmm1
    movsd RS_FLBASE+16(%rbp), %xmm2
    movsd RS_FLBASE+24(%rbp), %xmm3
    movsd RS_FLBASE+32(%rbp), %xmm4
    movsd RS_LBASE(%rbp), %xmm5
    movsd RS_LBASE+8(%rbp), %xmm6
    movsd RS_LBASE+16(%rbp), %xmm7
    movsd RS_LBASE+24(%rbp), %xmm8
    movsd RS_LBASE+48(%rbp), %xmm9
    movsd RS_SL(%rbp), %xmm10
    jmp .Lhllc_final_calc

.Lhllc_final_right:
    movsd RS_FRBASE(%rbp), %xmm0
    movsd RS_FRBASE+8(%rbp), %xmm1
    movsd RS_FRBASE+16(%rbp), %xmm2
    movsd RS_FRBASE+24(%rbp), %xmm3
    movsd RS_FRBASE+32(%rbp), %xmm4
    movsd RS_RBASE(%rbp), %xmm5
    movsd RS_RBASE+8(%rbp), %xmm6
    movsd RS_RBASE+16(%rbp), %xmm7
    movsd RS_RBASE+24(%rbp), %xmm8
    movsd RS_RBASE+48(%rbp), %xmm9
    movsd RS_SR(%rbp), %xmm10

.Lhllc_final_calc:
    movq VAR_FACEPTR(%rbp), %r9

    movsd RS_STAR(%rbp), %xmm11
    subsd %xmm5, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm0
    movsd %xmm0, (%r9)

    movapd %xmm5, %xmm12
    mulsd %xmm6, %xmm12
    movsd RS_STAR+8(%rbp), %xmm11
    subsd %xmm12, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm1
    movsd %xmm1, 8(%r9)

    movapd %xmm5, %xmm12
    mulsd %xmm7, %xmm12
    movsd RS_STAR+16(%rbp), %xmm11
    subsd %xmm12, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm2
    movsd %xmm2, 16(%r9)

    movapd %xmm5, %xmm12
    mulsd %xmm8, %xmm12
    movsd RS_STAR+24(%rbp), %xmm11
    subsd %xmm12, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm3
    movsd %xmm3, 24(%r9)

    movsd RS_STAR+32(%rbp), %xmm11
    subsd %xmm9, %xmm11
    mulsd %xmm10, %xmm11
    addsd %xmm11, %xmm4
    movsd %xmm4, 32(%r9)

.Lriemann_end:
    pop %r12
    pop %r9
    pop %rax
    ret

/* viscosity_local: VAR_F(%rbp) = face index. Adds viscous flux to output.
   Clobbers xmm*, rax, r8, r9. Preserves other GPRs. */
viscosity_local:
    push %rax
    push %r8
    push %r9

    movq VAR_F(%rbp), %rax
    decq %rax
    call qptr_local
    movq %rax, %r8

    movq VAR_F(%rbp), %rax
    call qptr_local
    movq %rax, %r9

    movsd (%r8), %xmm0
    movsd 8(%r8), %xmm1
    movsd 16(%r8), %xmm2
    movsd 24(%r8), %xmm3
    movsd 48(%r8), %xmm4

    movsd (%r9), %xmm5
    movsd 8(%r9), %xmm6
    movsd 16(%r9), %xmm7
    movsd 24(%r9), %xmm8
    movsd 48(%r9), %xmm9

    movapd %xmm1, %xmm10
    subsd %xmm6, %xmm10
    xorpd %xmm11, %xmm11
    maxsd %xmm11, %xmm10
    movsd ARG_CVISC(%rbp), %xmm12
    mulsd %xmm12, %xmm10

    movapd %xmm0, %xmm11
    subsd %xmm5, %xmm11
    mulsd %xmm10, %xmm11
    movsd %xmm11, RS_SCRATCH+16(%rbp)  /* d(rho) */

    movapd %xmm1, %xmm12
    mulsd %xmm0, %xmm12
    movapd %xmm6, %xmm14
    mulsd %xmm5, %xmm14
    subsd %xmm14, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm12, RS_SCRATCH+24(%rbp)  /* d(rho u) */

    movapd %xmm2, %xmm9
    mulsd %xmm0, %xmm9
    movapd %xmm7, %xmm14
    mulsd %xmm5, %xmm14
    subsd %xmm14, %xmm9
    mulsd %xmm10, %xmm9
    movsd %xmm9, RS_SCRATCH+32(%rbp)   /* d(rho v) */

    movsd 24(%r8), %xmm3
    mulsd (%r8), %xmm3
    movsd 24(%r9), %xmm14
    mulsd (%r9), %xmm14
    subsd %xmm14, %xmm3
    mulsd %xmm10, %xmm3
    movsd %xmm3, RS_SCRATCH+40(%rbp)   /* d(rho w) */

    /* E_A = 0.5*rhoA*(uA^2+vA^2+wA^2) + eA */
    movsd (%r8), %xmm0
    movsd 8(%r8), %xmm1
    movsd 16(%r8), %xmm2
    movsd 24(%r8), %xmm3
    movsd 48(%r8), %xmm4
    movapd %xmm1, %xmm13
    mulsd %xmm13, %xmm13
    movapd %xmm2, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm13
    movapd %xmm3, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm13
    mulsd %xmm0, %xmm13
    mulsd .Lhalf(%rip), %xmm13
    addsd %xmm4, %xmm13

    movsd (%r9), %xmm5
    movsd 8(%r9), %xmm6
    movsd 16(%r9), %xmm7
    movsd 24(%r9), %xmm8
    movsd 48(%r9), %xmm9
    movapd %xmm6, %xmm15
    mulsd %xmm15, %xmm15
    movapd %xmm7, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm15
    movapd %xmm8, %xmm14
    mulsd %xmm14, %xmm14
    addsd %xmm14, %xmm15
    mulsd %xmm5, %xmm15
    mulsd .Lhalf(%rip), %xmm15
    addsd %xmm9, %xmm15

    movapd %xmm13, %xmm0
    subsd %xmm15, %xmm0
    mulsd %xmm10, %xmm0
    movsd %xmm0, RS_SCRATCH+48(%rbp)  /* d(E) */

    movq VAR_FACEPTR(%rbp), %rax
    movsd (%rax), %xmm0
    addsd RS_SCRATCH+16(%rbp), %xmm0
    movsd %xmm0, (%rax)

    movsd 8(%rax), %xmm0
    addsd RS_SCRATCH+24(%rbp), %xmm0
    movsd %xmm0, 8(%rax)

    movsd 16(%rax), %xmm0
    addsd RS_SCRATCH+32(%rbp), %xmm0
    movsd %xmm0, 16(%rax)

    movsd 24(%rax), %xmm0
    addsd RS_SCRATCH+40(%rbp), %xmm0
    movsd %xmm0, 24(%rax)

    movsd 32(%rax), %xmm0
    addsd RS_SCRATCH+48(%rbp), %xmm0
    movsd %xmm0, 32(%rax)

    pop %r9
    pop %r8
    pop %rax
    ret

.section .rodata
.align 16
.Labsmask: .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.Lsignmask: .quad 0x8000000000000000, 0x8000000000000000
.align 8
.Ltiny99: .double 1e-99
.Lc085: .double 0.85
.Linv010: .double 10.0
.Lc075: .double 0.75
.Linv050: .double 2.0
.Lone: .double 1.0
.Lc1312: .double 1.0833333333333333
.Lquarter: .double 0.25
.Lfour: .double 4.0
.Lthree: .double 3.0
.Leps36: .double 1e-36
.Ltwo: .double 2.0
.Lseven: .double 7.0
.Leleven: .double 11.0
.Lfive: .double 5.0
.Lsixth: .double 0.16666666666666666
.Lp1: .double 0.1
.Lp6: .double 0.6
.Lp3: .double 0.3
.Lhalf: .double 0.5
