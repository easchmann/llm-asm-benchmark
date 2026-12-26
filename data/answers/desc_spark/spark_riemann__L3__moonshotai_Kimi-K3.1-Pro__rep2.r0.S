    .equ S_RHO, 0
    .equ S_U,   8
    .equ S_V,   16
    .equ S_W,   24
    .equ S_P,   32
    .equ S_G,   40
    .equ S_IE,  48
    .equ S_C,   56
    .equ S_E,   64
    .equ S_U0,  72
    .equ S_U1,  80
    .equ S_U2,  88
    .equ S_U3,  96
    .equ S_U4,  104
    .equ S_F0,  112
    .equ S_F1,  120
    .equ S_F2,  128
    .equ S_F3,  136
    .equ S_F4,  144

    .equ LEFT_BLOCK,  -160
    .equ RIGHT_BLOCK, -320
    .equ V_SL,   -328
    .equ V_SR,   -336
    .equ V_QS,   -344
    .equ V_PS,   -352
    .equ V_S,    -360
    .equ V_PROD, -368
    .equ V_DEN,  -376
    .equ V_R,    -384

    .text
    .p2align 4
    .globl spark_riemann
    .type spark_riemann, @function
spark_riemann:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $400, %rsp

    # Preserve tiny; all other calculations use xmm0-xmm5.
    movapd  %xmm0, %xmm15

    # At face f, the right state is qm cell f, initially cell 0.
    addq    $56, %rsi
    # There are n+1 faces.
    leaq    1(%rdi), %r10

.Lface_loop:
    # Test 0 < value < tiny for both densities and both pressures.
    xorpd   %xmm2, %xmm2

    movsd   0(%rdx), %xmm1
    comisd  %xmm2, %xmm1
    jbe     1f
    comisd  %xmm15, %xmm1
    jb      .Lzero_flux
1:
    movsd   32(%rdx), %xmm1
    comisd  %xmm2, %xmm1
    jbe     2f
    comisd  %xmm15, %xmm1
    jb      .Lzero_flux
2:
    movsd   0(%rsi), %xmm1
    comisd  %xmm2, %xmm1
    jbe     3f
    comisd  %xmm15, %xmm1
    jb      .Lzero_flux
3:
    movsd   32(%rsi), %xmm1
    comisd  %xmm2, %xmm1
    jbe     4f
    comisd  %xmm15, %xmm1
    jb      .Lzero_flux
4:

    # Load the left state from qp.
    leaq    LEFT_BLOCK(%rbp), %rax
    movsd   0(%rdx), %xmm0
    movsd   %xmm0, S_RHO(%rax)
    movsd   8(%rdx), %xmm0
    movsd   %xmm0, S_U(%rax)
    movsd   16(%rdx), %xmm0
    movsd   %xmm0, S_V(%rax)
    movsd   24(%rdx), %xmm0
    movsd   %xmm0, S_W(%rax)
    movsd   32(%rdx), %xmm0
    movsd   %xmm0, S_P(%rax)
    movsd   40(%rdx), %xmm0
    movsd   %xmm0, S_G(%rax)
    movsd   48(%rdx), %xmm0
    movsd   %xmm0, S_IE(%rax)

    # Left sound speed.
    movsd   S_G(%rax), %xmm0
    mulsd   S_P(%rax), %xmm0
    divsd   S_RHO(%rax), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, S_C(%rax)

    # Left total energy.
    movsd   S_U(%rax), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   S_V(%rax), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   S_W(%rax), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   S_RHO(%rax), %xmm0
    mulsd   .LC_half(%rip), %xmm0
    addsd   S_IE(%rax), %xmm0
    movsd   %xmm0, S_E(%rax)

    # Left conserved vector.
    movsd   S_RHO(%rax), %xmm0
    movsd   %xmm0, S_U0(%rax)
    movsd   %xmm0, %xmm1
    mulsd   S_U(%rax), %xmm1
    movsd   %xmm1, S_U1(%rax)
    movsd   %xmm1, S_F0(%rax)
    movsd   %xmm0, %xmm1
    mulsd   S_V(%rax), %xmm1
    movsd   %xmm1, S_U2(%rax)
    movsd   %xmm0, %xmm1
    mulsd   S_W(%rax), %xmm1
    movsd   %xmm1, S_U3(%rax)
    movsd   S_E(%rax), %xmm1
    movsd   %xmm1, S_U4(%rax)

    # Left physical flux.
    movsd   S_U1(%rax), %xmm0
    mulsd   S_U(%rax), %xmm0
    addsd   S_P(%rax), %xmm0
    movsd   %xmm0, S_F1(%rax)
    movsd   S_U1(%rax), %xmm0
    mulsd   S_V(%rax), %xmm0
    movsd   %xmm0, S_F2(%rax)
    movsd   S_U1(%rax), %xmm0
    mulsd   S_W(%rax), %xmm0
    movsd   %xmm0, S_F3(%rax)
    movsd   S_E(%rax), %xmm0
    addsd   S_P(%rax), %xmm0
    mulsd   S_U(%rax), %xmm0
    movsd   %xmm0, S_F4(%rax)

    # Load the right state from qm.
    leaq    RIGHT_BLOCK(%rbp), %rax
    movsd   0(%rsi), %xmm0
    movsd   %xmm0, S_RHO(%rax)
    movsd   8(%rsi), %xmm0
    movsd   %xmm0, S_U(%rax)
    movsd   16(%rsi), %xmm0
    movsd   %xmm0, S_V(%rax)
    movsd   24(%rsi), %xmm0
    movsd   %xmm0, S_W(%rax)
    movsd   32(%rsi), %xmm0
    movsd   %xmm0, S_P(%rax)
    movsd   40(%rsi), %xmm0
    movsd   %xmm0, S_G(%rax)
    movsd   48(%rsi), %xmm0
    movsd   %xmm0, S_IE(%rax)

    # Right sound speed.
    movsd   S_G(%rax), %xmm0
    mulsd   S_P(%rax), %xmm0
    divsd   S_RHO(%rax), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, S_C(%rax)

    # Right total energy.
    movsd   S_U(%rax), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   S_V(%rax), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   S_W(%rax), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   S_RHO(%rax), %xmm0
    mulsd   .LC_half(%rip), %xmm0
    addsd   S_IE(%rax), %xmm0
    movsd   %xmm0, S_E(%rax)

    # Right conserved vector.
    movsd   S_RHO(%rax), %xmm0
    movsd   %xmm0, S_U0(%rax)
    movsd   %xmm0, %xmm1
    mulsd   S_U(%rax), %xmm1
    movsd   %xmm1, S_U1(%rax)
    movsd   %xmm1, S_F0(%rax)
    movsd   %xmm0, %xmm1
    mulsd   S_V(%rax), %xmm1
    movsd   %xmm1, S_U2(%rax)
    movsd   %xmm0, %xmm1
    mulsd   S_W(%rax), %xmm1
    movsd   %xmm1, S_U3(%rax)
    movsd   S_E(%rax), %xmm1
    movsd   %xmm1, S_U4(%rax)

    # Right physical flux.
    movsd   S_U1(%rax), %xmm0
    mulsd   S_U(%rax), %xmm0
    addsd   S_P(%rax), %xmm0
    movsd   %xmm0, S_F1(%rax)
    movsd   S_U1(%rax), %xmm0
    mulsd   S_V(%rax), %xmm0
    movsd   %xmm0, S_F2(%rax)
    movsd   S_U1(%rax), %xmm0
    mulsd   S_W(%rax), %xmm0
    movsd   %xmm0, S_F3(%rax)
    movsd   S_E(%rax), %xmm0
    addsd   S_P(%rax), %xmm0
    mulsd   S_U(%rax), %xmm0
    movsd   %xmm0, S_F4(%rax)

    # Davis wave-speed estimates.
    leaq    LEFT_BLOCK(%rbp), %rax
    leaq    RIGHT_BLOCK(%rbp), %rdi

    movsd   S_U(%rax), %xmm0
    subsd   S_C(%rax), %xmm0
    movsd   S_U(%rdi), %xmm1
    subsd   S_C(%rdi), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, V_SL(%rbp)

    movsd   S_U(%rax), %xmm0
    addsd   S_C(%rax), %xmm0
    movsd   S_U(%rdi), %xmm1
    addsd   S_C(%rdi), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, V_SR(%rbp)

    # Select HLLE when requested and either adjacent shock flag is set.
    testq   %r8, %r8
    jz      .Luse_hllc
    movq    0(%rcx), %rax
    orq     8(%rcx), %rax
    jz      .Luse_hllc

    # HLLE: SL > 0 gives FL, SR < 0 gives FR.
    xorpd   %xmm1, %xmm1
    movsd   V_SL(%rbp), %xmm0
    comisd  %xmm1, %xmm0
    ja      .Lcopy_left_flux
    movsd   V_SR(%rbp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .Lcopy_right_flux

    # Central HLLE flux.
    leaq    LEFT_BLOCK(%rbp), %rax
    leaq    RIGHT_BLOCK(%rbp), %rdi
    movsd   V_SR(%rbp), %xmm3
    mulsd   V_SL(%rbp), %xmm3
    movsd   %xmm3, V_PROD(%rbp)
    movsd   V_SR(%rbp), %xmm4
    subsd   V_SL(%rbp), %xmm4
    movsd   %xmm4, V_DEN(%rbp)

    # Mass.
    movsd   V_SR(%rbp), %xmm0
    mulsd   S_F0(%rax), %xmm0
    movsd   V_SL(%rbp), %xmm1
    mulsd   S_F0(%rdi), %xmm1
    subsd   %xmm1, %xmm0
    movsd   S_U0(%rdi), %xmm2
    subsd   S_U0(%rax), %xmm2
    mulsd   V_PROD(%rbp), %xmm2
    addsd   %xmm2, %xmm0
    divsd   V_DEN(%rbp), %xmm0
    movsd   %xmm0, 0(%r9)

    # X momentum.
    movsd   V_SR(%rbp), %xmm0
    mulsd   S_F1(%rax), %xmm0
    movsd   V_SL(%rbp), %xmm1
    mulsd   S_F1(%rdi), %xmm1
    subsd   %xmm1, %xmm0
    movsd   S_U1(%rdi), %xmm2
    subsd   S_U1(%rax), %xmm2
    mulsd   V_PROD(%rbp), %xmm2
    addsd   %xmm2, %xmm0
    divsd   V_DEN(%rbp), %xmm0
    movsd   %xmm0, 8(%r9)

    # Y momentum.
    movsd   V_SR(%rbp), %xmm0
    mulsd   S_F2(%rax), %xmm0
    movsd   V_SL(%rbp), %xmm1
    mulsd   S_F2(%rdi), %xmm1
    subsd   %xmm1, %xmm0
    movsd   S_U2(%rdi), %xmm2
    subsd   S_U2(%rax), %xmm2
    mulsd   V_PROD(%rbp), %xmm2
    addsd   %xmm2, %xmm0
    divsd   V_DEN(%rbp), %xmm0
    movsd   %xmm0, 16(%r9)

    # Z momentum.
    movsd   V_SR(%rbp), %xmm0
    mulsd   S_F3(%rax), %xmm0
    movsd   V_SL(%rbp), %xmm1
    mulsd   S_F3(%rdi), %xmm1
    subsd   %xmm1, %xmm0
    movsd   S_U3(%rdi), %xmm2
    subsd   S_U3(%rax), %xmm2
    mulsd   V_PROD(%rbp), %xmm2
    addsd   %xmm2, %xmm0
    divsd   V_DEN(%rbp), %xmm0
    movsd   %xmm0, 24(%r9)

    # Energy.
    movsd   V_SR(%rbp), %xmm0
    mulsd   S_F4(%rax), %xmm0
    movsd   V_SL(%rbp), %xmm1
    mulsd   S_F4(%rdi), %xmm1
    subsd   %xmm1, %xmm0
    movsd   S_U4(%rdi), %xmm2
    subsd   S_U4(%rax), %xmm2
    mulsd   V_PROD(%rbp), %xmm2
    addsd   %xmm2, %xmm0
    divsd   V_DEN(%rbp), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext_face

.Luse_hllc:
    # HLLC supersonic left case: SL >= 0.
    xorpd   %xmm1, %xmm1
    movsd   V_SL(%rbp), %xmm0
    comisd  %xmm1, %xmm0
    jae     .Lcopy_left_flux

    leaq    LEFT_BLOCK(%rbp), %rax
    leaq    RIGHT_BLOCK(%rbp), %rdi

    # xmm0 = SR-uR, xmm1 = rhoR*(SR-uR),
    # xmm2 = rhoR*uR*(SR-uR).
    movsd   V_SR(%rbp), %xmm0
    subsd   S_U(%rdi), %xmm0
    movsd   S_RHO(%rdi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   S_U1(%rdi), %xmm2
    mulsd   %xmm0, %xmm2

    # xmm3 = SL-uL, xmm4 = rhoL*(SL-uL),
    # xmm5 = rhoL*uL*(SL-uL).
    movsd   V_SL(%rbp), %xmm3
    subsd   S_U(%rax), %xmm3
    movsd   S_RHO(%rax), %xmm4
    mulsd   %xmm3, %xmm4
    movsd   S_U1(%rax), %xmm5
    mulsd   %xmm3, %xmm5

    # Contact speed qs.
    subsd   %xmm5, %xmm2
    movsd   S_P(%rax), %xmm3
    subsd   S_P(%rdi), %xmm3
    addsd   %xmm3, %xmm2
    subsd   %xmm4, %xmm1
    movapd  %xmm2, %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, V_QS(%rbp)

    # Contact pressure ps = rhoL*(SL-uL)*(qs-uL)+pL.
    movsd   V_QS(%rbp), %xmm0
    subsd   S_U(%rax), %xmm0
    mulsd   %xmm4, %xmm0
    addsd   S_P(%rax), %xmm0
    movsd   %xmm0, V_PS(%rbp)

    xorpd   %xmm1, %xmm1
    movsd   V_QS(%rbp), %xmm0
    comisd  %xmm1, %xmm0
    jae     .Lhllc_choose_left

    movsd   V_SR(%rbp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .Lcopy_right_flux

    # qs < 0 and SR >= 0: use the right star state.
    leaq    RIGHT_BLOCK(%rbp), %rax
    movsd   V_SR(%rbp), %xmm0
    movsd   %xmm0, V_S(%rbp)
    jmp     .Lhllc_star

.Lhllc_choose_left:
    leaq    LEFT_BLOCK(%rbp), %rax
    movsd   V_SL(%rbp), %xmm0
    movsd   %xmm0, V_S(%rbp)

.Lhllc_star:
    # V_DEN = S-qs and V_R = (S-u)/(S-qs).
    movsd   V_S(%rbp), %xmm0
    subsd   V_QS(%rbp), %xmm0
    movsd   %xmm0, V_DEN(%rbp)
    movsd   V_S(%rbp), %xmm1
    subsd   S_U(%rax), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, V_R(%rbp)

    # Mass flux: F0 + S*(rho*r-U0).
    movsd   S_RHO(%rax), %xmm0
    mulsd   V_R(%rbp), %xmm0
    subsd   S_U0(%rax), %xmm0
    mulsd   V_S(%rbp), %xmm0
    addsd   S_F0(%rax), %xmm0
    movsd   %xmm0, 0(%r9)

    # X-momentum flux: star value is rho*r*qs.
    movsd   S_RHO(%rax), %xmm0
    mulsd   V_R(%rbp), %xmm0
    mulsd   V_QS(%rbp), %xmm0
    subsd   S_U1(%rax), %xmm0
    mulsd   V_S(%rbp), %xmm0
    addsd   S_F1(%rax), %xmm0
    movsd   %xmm0, 8(%r9)

    # Y-momentum flux: star value is rho*v*r.
    movsd   S_RHO(%rax), %xmm0
    mulsd   S_V(%rax), %xmm0
    mulsd   V_R(%rbp), %xmm0
    subsd   S_U2(%rax), %xmm0
    mulsd   V_S(%rbp), %xmm0
    addsd   S_F2(%rax), %xmm0
    movsd   %xmm0, 16(%r9)

    # Z-momentum flux: star value is rho*w*r.
    movsd   S_RHO(%rax), %xmm0
    mulsd   S_W(%rax), %xmm0
    mulsd   V_R(%rbp), %xmm0
    subsd   S_U3(%rax), %xmm0
    mulsd   V_S(%rbp), %xmm0
    addsd   S_F3(%rax), %xmm0
    movsd   %xmm0, 24(%r9)

    # Energy flux.
    movsd   S_E(%rax), %xmm0
    mulsd   V_R(%rbp), %xmm0
    movsd   V_PS(%rbp), %xmm1
    mulsd   V_QS(%rbp), %xmm1
    movsd   S_P(%rax), %xmm2
    mulsd   S_U(%rax), %xmm2
    subsd   %xmm2, %xmm1
    divsd   V_DEN(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    subsd   S_U4(%rax), %xmm0
    mulsd   V_S(%rbp), %xmm0
    addsd   S_F4(%rax), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext_face

.Lcopy_right_flux:
    leaq    RIGHT_BLOCK(%rbp), %rax
    jmp     .Lcopy_selected_flux

.Lcopy_left_flux:
    leaq    LEFT_BLOCK(%rbp), %rax

.Lcopy_selected_flux:
    movsd   S_F0(%rax), %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   S_F1(%rax), %xmm0
    movsd   %xmm0, 8(%r9)
    movsd   S_F2(%rax), %xmm0
    movsd   %xmm0, 16(%r9)
    movsd   S_F3(%rax), %xmm0
    movsd   %xmm0, 24(%r9)
    movsd   S_F4(%rax), %xmm0
    movsd   %xmm0, 32(%r9)
    jmp     .Lnext_face

.Lzero_flux:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r9)
    movsd   %xmm0, 8(%r9)
    movsd   %xmm0, 16(%r9)
    movsd   %xmm0, 24(%r9)
    movsd   %xmm0, 32(%r9)

.Lnext_face:
    addq    $56, %rdx
    addq    $56, %rsi
    addq    $8, %rcx
    addq    $40, %r9
    decq    %r10
    jnz     .Lface_loop

    leave
    ret
    .size spark_riemann, .-spark_riemann

    .section .rodata
    .p2align 3
.LC_half:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
