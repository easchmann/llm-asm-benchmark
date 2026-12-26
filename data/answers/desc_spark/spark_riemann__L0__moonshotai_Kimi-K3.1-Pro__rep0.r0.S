    .section .rodata
    .p2align 3
.LC_half:
    .double 0.5

    .text

    /* Stack-frame offsets. */
    .equ ST_UL,    0       /* 5 doubles */
    .equ ST_UR,   40       /* 5 doubles */
    .equ ST_FL,   80       /* 5 doubles */
    .equ ST_FR,  120       /* 5 doubles */
    .equ ST_US,  160       /* 5 doubles */
    .equ ST_RL,  200
    .equ ST_ULX, 208
    .equ ST_PL,  216
    .equ ST_RR,  224
    .equ ST_URX, 232
    .equ ST_PR,  240
    .equ ST_CL,  248
    .equ ST_CR,  256
    .equ ST_SL,  264
    .equ ST_SR,  272
    .equ ST_QS,  280
    .equ ST_S,   288
    .equ ST_PS,  296
    .equ ST_NL,  304
    .equ ST_NR,  312
    .equ ST_DS,  320

    .globl spark_riemann
    .type spark_riemann, @function
spark_riemann:
    /*
     * rdi = n, rsi = qm, rdx = qp, rcx = shock,
     * r8 = hybrid, xmm0 = tiny, r9 = flux.
     *
     * During the loop:
     *   rdi = number of faces remaining
     *   rdx = L
     *   rsi = R
     *   rcx = &shock[f]
     *   r9  = F
     *   xmm15 = tiny
     */
    subq    $344, %rsp
    movsd   %xmm0, %xmm15
    incq    %rdi
    addq    $56, %rsi

.Lface_loop:
    movsd   0(%rdx), %xmm1
    movsd   %xmm1, ST_RL(%rsp)
    movsd   8(%rdx), %xmm2
    movsd   %xmm2, ST_ULX(%rsp)
    movsd   32(%rdx), %xmm3
    movsd   %xmm3, ST_PL(%rsp)

    movsd   0(%rsi), %xmm4
    movsd   %xmm4, ST_RR(%rsp)
    movsd   8(%rsi), %xmm5
    movsd   %xmm5, ST_URX(%rsp)
    movsd   32(%rsi), %xmm6
    movsd   %xmm6, ST_PR(%rsp)

    /* Vacuum tests: x < tiny && x > 0. */
    xorpd   %xmm0, %xmm0

    movsd   ST_RL(%rsp), %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .Lvac_rr
    ucomisd %xmm15, %xmm1
    jb      .Lzero_flux

.Lvac_rr:
    movsd   ST_RR(%rsp), %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .Lvac_pl
    ucomisd %xmm15, %xmm1
    jb      .Lzero_flux

.Lvac_pl:
    movsd   ST_PL(%rsp), %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .Lvac_pr
    ucomisd %xmm15, %xmm1
    jb      .Lzero_flux

.Lvac_pr:
    movsd   ST_PR(%rsp), %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .Lvac_done
    ucomisd %xmm15, %xmm1
    jb      .Lzero_flux

.Lvac_done:
    /* Sound speeds. */
    movsd   40(%rdx), %xmm0
    mulsd   ST_PL(%rsp), %xmm0
    divsd   ST_RL(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, ST_CL(%rsp)

    movsd   40(%rsi), %xmm0
    mulsd   ST_PR(%rsp), %xmm0
    divsd   ST_RR(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, ST_CR(%rsp)

    /* SL = uL-cL < uR-cR ? uL-cL : uR-cR. */
    movsd   ST_ULX(%rsp), %xmm0
    subsd   ST_CL(%rsp), %xmm0
    movsd   ST_URX(%rsp), %xmm1
    subsd   ST_CR(%rsp), %xmm1
    movsd   %xmm1, ST_SL(%rsp)
    ucomisd %xmm1, %xmm0
    jp      .Lsl_done
    jae     .Lsl_done
    movsd   %xmm0, ST_SL(%rsp)
.Lsl_done:

    /* SR = uL+cL > uR+cR ? uL+cL : uR+cR. */
    movsd   ST_ULX(%rsp), %xmm0
    addsd   ST_CL(%rsp), %xmm0
    movsd   ST_URX(%rsp), %xmm1
    addsd   ST_CR(%rsp), %xmm1
    movsd   %xmm1, ST_SR(%rsp)
    ucomisd %xmm1, %xmm0
    jp      .Lsr_done
    jbe     .Lsr_done
    movsd   %xmm0, ST_SR(%rsp)
.Lsr_done:

    /* UL[4] = 0.5*rL*u2L + L[RHOE]. */
    movsd   ST_ULX(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%rdx), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rdx), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0

    movsd   .LC_half(%rip), %xmm1
    mulsd   ST_RL(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   48(%rdx), %xmm1
    movsd   %xmm1, ST_UL+32(%rsp)

    movsd   ST_RL(%rsp), %xmm0
    movsd   %xmm0, ST_UL+0(%rsp)

    movsd   ST_RL(%rsp), %xmm0
    mulsd   ST_ULX(%rsp), %xmm0
    movsd   %xmm0, ST_UL+8(%rsp)
    movsd   %xmm0, ST_FL+0(%rsp)

    movsd   ST_RL(%rsp), %xmm0
    mulsd   16(%rdx), %xmm0
    movsd   %xmm0, ST_UL+16(%rsp)

    movsd   ST_RL(%rsp), %xmm0
    mulsd   24(%rdx), %xmm0
    movsd   %xmm0, ST_UL+24(%rsp)

    /* Left physical flux. */
    movsd   ST_FL+0(%rsp), %xmm0
    mulsd   ST_ULX(%rsp), %xmm0
    addsd   ST_PL(%rsp), %xmm0
    movsd   %xmm0, ST_FL+8(%rsp)

    movsd   ST_FL+0(%rsp), %xmm0
    mulsd   16(%rdx), %xmm0
    movsd   %xmm0, ST_FL+16(%rsp)

    movsd   ST_FL+0(%rsp), %xmm0
    mulsd   24(%rdx), %xmm0
    movsd   %xmm0, ST_FL+24(%rsp)

    movsd   ST_UL+32(%rsp), %xmm0
    addsd   ST_PL(%rsp), %xmm0
    mulsd   ST_ULX(%rsp), %xmm0
    movsd   %xmm0, ST_FL+32(%rsp)

    /* UR[4] = 0.5*rR*u2R + R[RHOE]. */
    movsd   ST_URX(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   16(%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   24(%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0

    movsd   .LC_half(%rip), %xmm1
    mulsd   ST_RR(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   48(%rsi), %xmm1
    movsd   %xmm1, ST_UR+32(%rsp)

    movsd   ST_RR(%rsp), %xmm0
    movsd   %xmm0, ST_UR+0(%rsp)

    movsd   ST_RR(%rsp), %xmm0
    mulsd   ST_URX(%rsp), %xmm0
    movsd   %xmm0, ST_UR+8(%rsp)
    movsd   %xmm0, ST_FR+0(%rsp)

    movsd   ST_RR(%rsp), %xmm0
    mulsd   16(%rsi), %xmm0
    movsd   %xmm0, ST_UR+16(%rsp)

    movsd   ST_RR(%rsp), %xmm0
    mulsd   24(%rsi), %xmm0
    movsd   %xmm0, ST_UR+24(%rsp)

    /* Right physical flux. */
    movsd   ST_FR+0(%rsp), %xmm0
    mulsd   ST_URX(%rsp), %xmm0
    addsd   ST_PR(%rsp), %xmm0
    movsd   %xmm0, ST_FR+8(%rsp)

    movsd   ST_FR+0(%rsp), %xmm0
    mulsd   16(%rsi), %xmm0
    movsd   %xmm0, ST_FR+16(%rsp)

    movsd   ST_FR+0(%rsp), %xmm0
    mulsd   24(%rsi), %xmm0
    movsd   %xmm0, ST_FR+24(%rsp)

    movsd   ST_UR+32(%rsp), %xmm0
    addsd   ST_PR(%rsp), %xmm0
    mulsd   ST_URX(%rsp), %xmm0
    movsd   %xmm0, ST_FR+32(%rsp)

    /* Select HLL on hybrid shocks, otherwise HLLC. */
    testq   %r8, %r8
    je      .Lregular
    cmpq    $0, 0(%rcx)
    jne     .Lhll
    cmpq    $0, 8(%rcx)
    je      .Lregular

.Lhll:
    xorpd   %xmm7, %xmm7

    movsd   ST_SL(%rsp), %xmm0
    ucomisd %xmm7, %xmm0
    ja      .Lcopy_fl              /* SL > 0 */

    movsd   ST_SR(%rsp), %xmm0
    ucomisd %xmm0, %xmm7           /* compare 0 with SR */
    ja      .Lcopy_fr              /* SR < 0 */

    /* xmm5 = SR-SL, xmm4 = SR*SL. */
    movsd   ST_SR(%rsp), %xmm5
    subsd   ST_SL(%rsp), %xmm5
    movsd   ST_SR(%rsp), %xmm4
    mulsd   ST_SL(%rsp), %xmm4

    xorl    %eax, %eax
.Lhll_component:
    movsd   ST_SR(%rsp), %xmm0
    mulsd   ST_FL(%rsp,%rax,1), %xmm0
    movsd   ST_SL(%rsp), %xmm1
    mulsd   ST_FR(%rsp,%rax,1), %xmm1
    subsd   %xmm1, %xmm0

    movsd   ST_UR(%rsp,%rax,1), %xmm2
    subsd   ST_UL(%rsp,%rax,1), %xmm2
    mulsd   %xmm4, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm5, %xmm0
    movsd   %xmm0, (%r9,%rax,1)

    addq    $8, %rax
    cmpq    $40, %rax
    jne     .Lhll_component
    jmp     .Ladvance

.Lregular:
    xorpd   %xmm7, %xmm7
    movsd   ST_SL(%rsp), %xmm0
    ucomisd %xmm7, %xmm0
    jae     .Lcopy_fl              /* SL >= 0 */

    /* Wave-speed differences used by qs. */
    movsd   ST_SR(%rsp), %xmm1
    subsd   ST_URX(%rsp), %xmm1
    movsd   %xmm1, ST_NR(%rsp)

    movsd   ST_SL(%rsp), %xmm2
    subsd   ST_ULX(%rsp), %xmm2
    movsd   %xmm2, ST_NL(%rsp)

    /* qs numerator. */
    movsd   ST_RR(%rsp), %xmm3
    mulsd   ST_URX(%rsp), %xmm3
    mulsd   %xmm1, %xmm3

    movsd   ST_RL(%rsp), %xmm4
    mulsd   ST_ULX(%rsp), %xmm4
    mulsd   %xmm2, %xmm4

    subsd   %xmm4, %xmm3
    addsd   ST_PL(%rsp), %xmm3
    subsd   ST_PR(%rsp), %xmm3

    /* qs denominator and division. */
    movsd   ST_RR(%rsp), %xmm4
    mulsd   %xmm1, %xmm4
    movsd   ST_RL(%rsp), %xmm5
    mulsd   %xmm2, %xmm5
    subsd   %xmm5, %xmm4
    divsd   %xmm4, %xmm3
    movsd   %xmm3, ST_QS(%rsp)

    /* ps = rL*nL*(qs-uL) + pL. */
    movsd   ST_QS(%rsp), %xmm0
    subsd   ST_ULX(%rsp), %xmm0
    movsd   ST_RL(%rsp), %xmm1
    mulsd   ST_NL(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   ST_PL(%rsp), %xmm1
    movsd   %xmm1, ST_PS(%rsp)

    xorpd   %xmm7, %xmm7
    movsd   ST_QS(%rsp), %xmm0
    ucomisd %xmm7, %xmm0
    jae     .Lstar_left

    movsd   ST_SR(%rsp), %xmm0
    ucomisd %xmm7, %xmm0
    jae     .Lstar_right
    jmp     .Lcopy_fr

.Lstar_left:
    movsd   ST_SL(%rsp), %xmm0
    movsd   %xmm0, ST_S(%rsp)
    subsd   ST_QS(%rsp), %xmm0
    movsd   %xmm0, ST_DS(%rsp)     /* dL */

    leaq    ST_UL(%rsp), %r11
    leaq    ST_FL(%rsp), %r10

    movsd   ST_UL+0(%rsp), %xmm0
    mulsd   ST_NL(%rsp), %xmm0
    divsd   ST_DS(%rsp), %xmm0
    movsd   %xmm0, ST_US+0(%rsp)
    mulsd   ST_QS(%rsp), %xmm0
    movsd   %xmm0, ST_US+8(%rsp)

    movsd   ST_UL+16(%rsp), %xmm0
    mulsd   ST_NL(%rsp), %xmm0
    divsd   ST_DS(%rsp), %xmm0
    movsd   %xmm0, ST_US+16(%rsp)

    movsd   ST_UL+24(%rsp), %xmm0
    mulsd   ST_NL(%rsp), %xmm0
    divsd   ST_DS(%rsp), %xmm0
    movsd   %xmm0, ST_US+24(%rsp)

    movsd   ST_UL+32(%rsp), %xmm0
    mulsd   ST_NL(%rsp), %xmm0
    divsd   ST_DS(%rsp), %xmm0

    movsd   ST_PS(%rsp), %xmm1
    mulsd   ST_QS(%rsp), %xmm1
    movsd   ST_PL(%rsp), %xmm2
    mulsd   ST_ULX(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   ST_DS(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, ST_US+32(%rsp)
    jmp     .Lstar_flux

.Lstar_right:
    movsd   ST_SR(%rsp), %xmm0
    movsd   %xmm0, ST_S(%rsp)
    subsd   ST_QS(%rsp), %xmm0
    movsd   %xmm0, ST_DS(%rsp)     /* dR */

    leaq    ST_UR(%rsp), %r11
    leaq    ST_FR(%rsp), %r10

    movsd   ST_UR+0(%rsp), %xmm0
    mulsd   ST_NR(%rsp), %xmm0
    divsd   ST_DS(%rsp), %xmm0
    movsd   %xmm0, ST_US+0(%rsp)
    mulsd   ST_QS(%rsp), %xmm0
    movsd   %xmm0, ST_US+8(%rsp)

    movsd   ST_UR+16(%rsp), %xmm0
    mulsd   ST_NR(%rsp), %xmm0
    divsd   ST_DS(%rsp), %xmm0
    movsd   %xmm0, ST_US+16(%rsp)

    movsd   ST_UR+24(%rsp), %xmm0
    mulsd   ST_NR(%rsp), %xmm0
    divsd   ST_DS(%rsp), %xmm0
    movsd   %xmm0, ST_US+24(%rsp)

    movsd   ST_UR+32(%rsp), %xmm0
    mulsd   ST_NR(%rsp), %xmm0
    divsd   ST_DS(%rsp), %xmm0

    movsd   ST_PS(%rsp), %xmm1
    mulsd   ST_QS(%rsp), %xmm1
    movsd   ST_PR(%rsp), %xmm2
    mulsd   ST_URX(%rsp), %xmm2
    subsd   %xmm2, %xmm1
    divsd   ST_DS(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, ST_US+32(%rsp)

.Lstar_flux:
    /* F[v] = FF[v] + S*(US[v]-U[v]). */
    xorl    %eax, %eax
.Lstar_component:
    movsd   ST_US(%rsp,%rax,1), %xmm0
    subsd   (%r11,%rax,1), %xmm0
    movsd   ST_S(%rsp), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%r10,%rax,1), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r9,%rax,1)

    addq    $8, %rax
    cmpq    $40, %rax
    jne     .Lstar_component
    jmp     .Ladvance

.Lcopy_fl:
    leaq    ST_FL(%rsp), %r10
    jmp     .Lcopy_selected

.Lcopy_fr:
    leaq    ST_FR(%rsp), %r10

.Lcopy_selected:
    xorl    %eax, %eax
.Lcopy_component:
    movsd   (%r10,%rax,1), %xmm0
    movsd   %xmm0, (%r9,%rax,1)
    addq    $8, %rax
    cmpq    $40, %rax
    jne     .Lcopy_component
    jmp     .Ladvance

.Lzero_flux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   %xmm0, 8(%r9)
    movsd   %xmm0, 16(%r9)
    movsd   %xmm0, 24(%r9)
    movsd   %xmm0, 32(%r9)

.Ladvance:
    addq    $56, %rdx
    addq    $56, %rsi
    addq    $40, %r9
    addq    $8, %rcx
    decq    %rdi
    jne     .Lface_loop

    addq    $344, %rsp
    ret

    .size spark_riemann, .-spark_riemann
    .section .note.GNU-stack,"",@progbits
