/* call-id: 148708 */
.text
.globl ni_faceflux
.type ni_faceflux,@function

.set L_tiny,      -8
.set L_smalldens, -16
.set L_smallpres, -24
.set L_cvisc,     -32
.set L_n,         -40
.set L_q,         -48
.set L_shock,     -56
.set L_hybrid,    -64
.set L_flux,      -72
.set L_f,         -80
.set L_A,         -88
.set L_B,         -96
.set L_H,         -104

.set L_QpA,       -176
.set L_QmB,       -248

.set FRAME_SIZE, 512

ni_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    sub     $FRAME_SIZE, %rsp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movsd   %xmm0, L_tiny(%rbp)
    movsd   %xmm1, L_smalldens(%rbp)
    movsd   %xmm2, L_smallpres(%rbp)
    movsd   %xmm3, L_cvisc(%rbp)
    mov     %rdi, L_n(%rbp)
    mov     %rsi, L_q(%rbp)
    mov     %rdx, L_shock(%rbp)
    mov     %rcx, L_hybrid(%rbp)
    mov     16(%rbp), %rax
    mov     %rax, L_flux(%rbp)

    movq    $0, L_f(%rbp)

.Lface_loop:
    mov     L_f(%rbp), %rax
    cmp     L_n(%rbp), %rax
    jg      .Ldone

    mov     %rax, %r15
    lea     -1(%r15), %rax
    mov     %rax, L_A(%rbp)
    mov     %r15, L_B(%rbp)

    mov     L_A(%rbp), %rdi
    lea     L_QpA(%rbp), %rsi
    mov     $1, %rdx
    call    recon_cell

    mov     L_B(%rbp), %rdi
    lea     L_QmB(%rbp), %rsi
    xor     %rdx, %rdx
    call    recon_cell

    movsd   L_smalldens(%rbp), %xmm0
    movsd   L_QpA+0(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, L_QpA+0(%rbp)
    movsd   L_QmB+0(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, L_QmB+0(%rbp)

    movsd   L_smallpres(%rbp), %xmm0
    movsd   L_QpA+32(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, L_QpA+32(%rbp)
    movsd   L_QmB+32(%rbp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, L_QmB+32(%rbp)

    mov     L_shock(%rbp), %rbx
    mov     L_A(%rbp), %rax
    lea     1(%rax), %rcx
    mov     (%rbx,%rcx,8), %rax
    mov     L_B(%rbp), %rdx
    lea     1(%rdx), %rcx
    mov     (%rbx,%rcx,8), %rdx
    or      %rdx, %rax
    setne   %al
    movzbl  %al, %eax
    mov     %rax, L_H(%rbp)

    mov     %r15, %rdi
    call    riemann_face

    mov     %r15, %rdi
    call    add_visc

    mov     L_f(%rbp), %rax
    inc     %rax
    mov     %rax, L_f(%rbp)
    jmp     .Lface_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    mov     %rbp, %rsp
    pop     %rbp
    ret
.size ni_faceflux, .-ni_faceflux

/* ===================== recon_cell(C, outptr, plus) ===================== */
/* All intermediate values kept on local stack frame; q loaded directly
   via L_q(%rbp) (rbp still points to the caller's frame base, which is
   valid since recon_cell does not move rbp). */
.type recon_cell,@function
recon_cell:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $512, %rsp

    .set S_C,      0
    .set S_out,    8
    .set S_plus,   16
    .set S_fC,     24
    .set S_dp1,    32
    .set S_P1,     40
    .set S_P2,     48
    .set S_P3,     56
    .set S_M1,     64
    .set S_M2,     72
    .set S_M3,     80
    .set S_b1,     88
    .set S_b2,     96
    .set S_b3,     104
    .set S_tau5,   112
    .set S_qm2,    120
    .set S_qm1,    128
    .set S_q0,     136
    .set S_q1,     144
    .set S_q2,     152
    .set S_qplus,  160
    .set S_qminus, 168
    .set S_a1,     176
    .set S_a2,     184
    .set S_a3,     192
    .set S_bC,     200   /* b_C saved separately */
    .set S_ZC,     208   /* Z_C saved separately */
    .set S_pm1,    216   /* p_{C+1} */
    .set S_pm2,    224   /* p_{C-1} */
    .set S_pp2,    232   /* p_{C+2} */
    .set S_pp2n,   240   /* p_{C-2} */
    .set S_pC,     248   /* p_C */
    .set S_gC,     256   /* gamma_C */
    .set S_uC,     264   /* u_C */
    .set S_uC1,    272   /* u_{C+1} */

    mov     %rdi, S_C(%rsp)
    mov     %rsi, S_out(%rsp)
    mov     %rdx, S_plus(%rsp)
    mov     %rdi, %r14           /* r14 = C, preserved (callee-saved) */
    mov     L_q(%rbp), %r15      /* r15 = base of q array, preserved */

    /* helper macro-like loads done inline using r15 and cell index */
    /* load p_{C+1}: idx = C+1+3 = C+4 */
    lea     4(%r14), %rax
    imul    $7, %rax, %rax
    lea     4(%rax), %rax
    movsd   (%r15,%rax,8), %xmm0
    movsd   %xmm0, S_pm1(%rsp)

    /* p_{C-1}: idx = C-1+3 = C+2 */
    lea     2(%r14), %rax
    imul    $7, %rax, %rax
    lea     4(%rax), %rax
    movsd   (%r15,%rax,8), %xmm0
    movsd   %xmm0, S_pm2(%rsp)

    /* p_{C+2}: idx = C+2+3 = C+5 */
    lea     5(%r14), %rax
    imul    $7, %rax, %rax
    lea     4(%rax), %rax
    movsd   (%r15,%rax,8), %xmm0
    movsd   %xmm0, S_pp2(%rsp)

    /* p_{C-2}: idx = C-2+3 = C+1 */
    lea     1(%r14), %rax
    imul    $7, %rax, %rax
    lea     4(%rax), %rax
    movsd   (%r15,%rax,8), %xmm0
    movsd   %xmm0, S_pp2n(%rsp)

    /* p_C: idx = C+3 */
    lea     3(%r14), %rax
    imul    $7, %rax, %rax
    lea     4(%rax), %rax
    movsd   (%r15,%rax,8), %xmm0
    movsd   %xmm0, S_pC(%rsp)

    /* gamma_C: idx = C+3, offset 5 */
    lea     3(%r14), %rax
    imul    $7, %rax, %rax
    lea     5(%rax), %rax
    movsd   (%r15,%rax,8), %xmm0
    movsd   %xmm0, S_gC(%rsp)

    /* u_C: idx=C+3, offset 1 */
    lea     3(%r14), %rax
    imul    $7, %rax, %rax
    lea     1(%rax), %rax
    movsd   (%r15,%rax,8), %xmm0
    movsd   %xmm0, S_uC(%rsp)

    /* u_{C+1}: idx=C+4, offset 1 */
    lea     4(%r14), %rax
    imul    $7, %rax, %rax
    lea     1(%rax), %rax
    movsd   (%r15,%rax,8), %xmm0
    movsd   %xmm0, S_uC1(%rsp)

    /* Delta p_C = |p_{C+1} - p_{C-1}| */
    movsd   S_pm1(%rsp), %xmm0
    subsd   S_pm2(%rsp), %xmm0
    movabs  $0x7fffffffffffffff, %rax
    movq    %rax, %xmm9
    andpd   %xmm9, %xmm0
    movsd   %xmm0, S_dp1(%rsp)

    /* b_C = Delta p_C / max(eta, |p_{C+2}-p_{C-2}|) */
    movsd   S_pp2(%rsp), %xmm1
    subsd   S_pp2n(%rsp), %xmm1
    andpd   %xmm9, %xmm1
    movsd   .Leta(%rip), %xmm2
    maxsd   %xmm2, %xmm1
    movsd   S_dp1(%rsp), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, S_bC(%rsp)

    /* Z_C = Delta p_C / (gamma_C * p_C) */
    movsd   S_gC(%rsp), %xmm1
    mulsd   S_pC(%rsp), %xmm1
    movsd   S_dp1(%rsp), %xmm0
    divsd   %xmm1, %xmm0
    movsd   %xmm0, S_ZC(%rsp)

    /* a_C = clamp01((0.85 - b_C)/0.10) */
    movsd   .Lc085(%rip), %xmm0
    subsd   S_bC(%rsp), %xmm0
    mulsd   .Linv010(%rip), %xmm0
    movsd   .Lone(%rip), %xmm2
    minsd   %xmm2, %xmm0
    xorpd   %xmm3, %xmm3
    maxsd   %xmm3, %xmm0
    movsd   %xmm0, S_b3(%rsp)         /* a_C */

    /* candidate = max(a_C, min(1, (0.75-Z_C)/0.5)) */
    movsd   .Lc075(%rip), %xmm0
    subsd   S_ZC(%rsp), %xmm0
    mulsd   .Linv05(%rip), %xmm0
    minsd   %xmm2, %xmm0
    maxsd   S_b3(%rsp), %xmm0
    movsd   %xmm0, S_tau5(%rsp)        /* candidate f value */

    /* f_C: if u_{C+1} < u_C then candidate else 1 */
    movsd   S_uC1(%rsp), %xmm0
    movsd   S_uC(%rsp), %xmm1
    comisd  %xmm0, %xmm1
    jb      .Luse_cand
    movsd   .Lone(%rip), %xmm0
    jmp     .Lfc_done
.Luse_cand:
    movsd   S_tau5(%rsp), %xmm0
.Lfc_done:
    movsd   %xmm0, S_fC(%rsp)

    xor     %r12, %r12
.Lvar_loop:
    /* load q_{-2}..q_2 for variable r12, cell index C+k, var offset r12 */
    /* idx = (C+k+3), addr = r15 + 8*(7*idx + var) */
    lea     -2(%r14), %rax
    add     $3, %rax
    imul    $7, %rax, %rax
    add     %r12, %rax
    movsd   (%r15,%rax,8), %xmm0
    movsd   %xmm0, S_qm2(%rsp)

    lea     -1(%r14), %rax
    add     $3, %rax
    imul    $7, %rax, %rax
    add     %r12, %rax
    movsd   (%r15,%rax,8), %xmm0
    movsd   %xmm0, S_qm1(%rsp)

    lea     0(%r14), %rax
    add     $3, %rax
    imul    $7, %rax, %rax
    add     %r12, %rax
    movsd   (%r15,%rax,8), %xmm0
    movsd   %xmm0, S_q0(%rsp)

    lea     1(%r14), %rax
    add     $3, %rax
    imul    $7, %rax, %rax
    add     %r12, %rax
    movsd   (%r15,%rax,8), %xmm0
    movsd   %xmm0, S_q1(%rsp)

    lea     2(%r14), %rax
    add     $3, %rax
    imul    $7, %rax, %rax
    add     %r12, %rax
    movsd   (%r15,%rax,8), %xmm0
    movsd   %xmm0, S_q2(%rsp)

    /* P1,P2,P3 */
    movsd   S_qm2(%rsp), %xmm0
    mulsd   .Lthird(%rip), %xmm0
    movsd   S_qm1(%rsp), %xmm1
    mulsd   .Lseven6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   S_q0(%rsp), %xmm1
    mulsd   .Leleven6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, S_P1(%rsp)

    movsd   S_qm1(%rsp), %xmm0
    mulsd   .Lsixth(%rip), %xmm0
    movsd   S_q0(%rsp), %xmm1
    mulsd   .Lfive6(%rip), %xmm1
    subsd   %xmm0, %xmm1
    movsd   S_q1(%rsp), %xmm0
    mulsd   .Lthird(%rip), %xmm0
    addsd   %xmm0, %xmm1
    movsd   %xmm1, S_P2(%rsp)

    movsd   S_q0(%rsp), %xmm0
    mulsd   .Lthird(%rip), %xmm0
    movsd   S_q1(%rsp), %xmm1
    mulsd   .Lfive6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   S_q2(%rsp), %xmm1
    mulsd   .Lsixth(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, S_P3(%rsp)

    /* M1,M2,M3 */
    movsd   S_qm2(%rsp), %xmm0
    mulsd   .Lsixth(%rip), %xmm0
    movsd   S_qm1(%rsp), %xmm1
    mulsd   .Lfive6(%rip), %xmm1
    subsd   %xmm0, %xmm1
    movsd   S_q0(%rsp), %xmm0
    mulsd   .Lthird(%rip), %xmm0
    addsd   %xmm0, %xmm1
    movsd   %xmm1, S_M1(%rsp)

    movsd   S_qm1(%rsp), %xmm0
    mulsd   .Lthird(%rip), %xmm0
    movsd   S_q0(%rsp), %xmm1
    mulsd   .Lfive6(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   S_q1(%rsp), %xmm1
    mulsd   .Lsixth(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, S_M2(%rsp)

    movsd   S_q0(%rsp), %xmm0
    mulsd   .Leleven6(%rip), %xmm0
    movsd   S_q1(%rsp), %xmm1
    mulsd   .Lseven6(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   S_q2(%rsp), %xmm1
    mulsd   .Lthird(%rip), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, S_M3(%rsp)

    /* beta1 */
    movsd   S_qm2(%rsp), %xmm0
    movsd   S_qm1(%rsp), %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    movsd   S_q0(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .Lthirteen12(%rip), %xmm0
    movsd   %xmm0, %xmm4

    movsd   S_qm1(%rsp), %xmm0
    mulsd   .Lfour(%rip), %xmm0
    movsd   S_qm2(%rsp), %xmm1
    subsd   %xmm0, %xmm1
    movsd   S_q0(%rsp), %xmm0
    mulsd   .Lthreec(%rip), %xmm0
    addsd   %xmm0, %xmm1
    mulsd   %xmm1, %xmm1
    mulsd   .Lquarter(%rip), %xmm1
    addsd   %xmm4, %xmm1
    movsd   %xmm1, S_b1(%rsp)

    /* beta2 */
    movsd   S_qm1(%rsp), %xmm0
    movsd   S_q0(%rsp), %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    movsd   S_q1(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .Lthirteen12(%rip), %xmm0
    movsd   %xmm0, %xmm4

    movsd   S_qm1(%rsp), %xmm0
    subsd   S_q1(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .Lquarter(%rip), %xmm0
    addsd   %xmm4, %xmm0
    movsd   %xmm0, S_b2(%rsp)

    /* beta3 */
    movsd   S_q0(%rsp), %xmm0
    movsd   S_q1(%rsp), %xmm1
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    movsd   S_q2(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .Lthirteen12(%rip), %xmm0
    movsd   %xmm0, %xmm4

    movsd   S_q0(%rsp), %xmm0
    mulsd   .Lthreec(%rip), %xmm0
    movsd   S_q1(%rsp), %xmm1
    mulsd   .Lfour(%rip), %xmm1
    subsd   %xmm1, %xmm0
    movsd   S_q2(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm0, %xmm0
    mulsd   .Lquarter(%rip), %xmm0
    addsd   %xmm4, %xmm0
    movsd   %xmm0, S_b3(%rsp)

    /* tau5 = |beta1 - beta3| */
    movsd   S_b1(%rsp), %xmm0
    subsd   S_b3(%rsp), %xmm0
    movabs  $0x7fffffffffffffff, %rax
    movq    %rax, %xmm1
    andpd   %xmm1, %xmm0
    movsd   %xmm0, S_tau5(%rsp)

    movsd   .Leps36(%rip), %xmm9
    movsd   .Lone(%rip), %xmm8

    /* plus-side alphas */
    movsd   S_b1(%rsp), %xmm0
    addsd   %xmm9, %xmm0
    movsd   S_tau5(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   %xmm8, %xmm1
    mulsd   .Lg_p0(%rip), %xmm1
    movsd   %xmm1, S_a1(%rsp)

    movsd   S_b2(%rsp), %xmm0
    addsd   %xmm9, %xmm0
    movsd   S_tau5(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   %xmm8, %xmm1
    mulsd   .Lg_p1(%rip), %xmm1
    movsd   %xmm1, S_a2(%rsp)

    movsd   S_b3(%rsp), %xmm0
    addsd   %xmm9, %xmm0
    movsd   S_tau5(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   %xmm8, %xmm1
    mulsd   .Lg_p2(%rip), %xmm1
    movsd   %xmm1, S_a3(%rsp)

    movsd   S_a1(%rsp), %xmm0
    movsd   S_a2(%rsp), %xmm1
    movsd   S_a3(%rsp), %xmm2
    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3

    divsd   %xmm3, %xmm0
    divsd   %xmm3, %xmm1
    divsd   %xmm3, %xmm2

    movsd   S_P1(%rsp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   S_P2(%rsp), %xmm5
    mulsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm4
    movsd   S_P3(%rsp), %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4

    movsd   S_fC(%rsp), %xmm6
    mulsd   %xmm6, %xmm4
    movsd   .Lone(%rip), %xmm5
    subsd   %xmm6, %xmm5
    movsd   S_q0(%rsp), %xmm7
    mulsd   %xmm7, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, S_qplus(%rsp)

    /* minus-side alphas */
    movsd   S_b1(%rsp), %xmm0
    addsd   %xmm9, %xmm0
    movsd   S_tau5(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   %xmm8, %xmm1
    mulsd   .Lg_m0(%rip), %xmm1
    movsd   %xmm1, S_a1(%rsp)

    movsd   S_b2(%rsp), %xmm0
    addsd   %xmm9, %xmm0
    movsd   S_tau5(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   %xmm8, %xmm1
    mulsd   .Lg_m1(%rip), %xmm1
    movsd   %xmm1, S_a2(%rsp)

    movsd   S_b3(%rsp), %xmm0
    addsd   %xmm9, %xmm0
    movsd   S_tau5(%rsp), %xmm1
    divsd   %xmm0, %xmm1
    addsd   %xmm8, %xmm1
    mulsd   .Lg_m2(%rip), %xmm1
    movsd   %xmm1, S_a3(%rsp)

    movsd   S_a1(%rsp), %xmm0
    movsd   S_a2(%rsp), %xmm1
    movsd   S_a3(%rsp), %xmm2
    movsd   %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3

    divsd   %xmm3, %xmm0
    divsd   %xmm3, %xmm1
    divsd   %xmm3, %xmm2

    movsd   S_M1(%rsp), %xmm4
    mulsd   %xmm0, %xmm4
    movsd   S_M2(%rsp), %xmm5
    mulsd   %xmm1, %xmm5
    addsd   %xmm5, %xmm4
    movsd   S_M3(%rsp), %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4

    movsd   S_fC(%rsp), %xmm6
    mulsd   %xmm6, %xmm4
    movsd   .Lone(%rip), %xmm5
    subsd   %xmm6, %xmm5
    movsd   S_q0(%rsp), %xmm7
    mulsd   %xmm7, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, S_qminus(%rsp)

    movsd   S_qplus(%rsp), %xmm0
    subsd   S_q0(%rsp), %xmm0
    movsd   S_q0(%rsp), %xmm1
    subsd   S_qminus(%rsp), %xmm1
    mulsd   %xmm1, %xmm0
    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm0
    ja      .Lmono_ok
    movsd   S_q0(%rsp), %xmm0
    movsd   %xmm0, S_qplus(%rsp)
    movsd   %xmm0, S_qminus(%rsp)
.Lmono_ok:

    mov     S_plus(%rsp), %rax
    test    %rax, %rax
    jz      .Lstore_minus
    movsd   S_qplus(%rsp), %xmm0
    jmp     .Lstore_now
.Lstore_minus:
    movsd   S_qminus(%rsp), %xmm0
.Lstore_now:
    mov     S_out(%rsp), %rbx
    mov     %r12, %rax
    lea     (%rbx,%rax,8), %rbx
    movsd   %xmm0, (%rbx)

    inc     %r12
    cmp     $7, %r12
    jl      .Lvar_loop

    add     $512, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
.size recon_cell, .-recon_cell

/* ===================== riemann_face(f) ===================== */
.type riemann_face,@function
riemann_face:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    sub     $512, %rsp

    .set R_f,    0
    .set R_rL,   8
    .set R_uL,   16
    .set R_vL,   24
    .set R_wL,   32
    .set R_pL,   40
    .set R_gL,   48
    .set R_eL,   56
    .set R_rR,   64
    .set R_uR,   72
    .set R_vR,   80
    .set R_wR,   88
    .set R_pR,   96
    .set R_gR,   104
    .set R_eR,   112
    .set R_cL,   120
    .set R_cR,   128
    .set R_SL,   136
    .set R_SR,   144
    .set R_EL,   152
    .set R_ER,   160
    .set R_qs,   168
    .set R_pstar,176
    .set R_FL,   184   /* 5 doubles */
    .set R_FR,   224
    .set R_UL,   264
    .set R_UR,   304
    .set R_USL,  344
    .set R_USR,  384

    mov     %rdi, R_f(%rsp)

    movsd   L_QpA+0(%rbp), %xmm0
    movsd   %xmm0, R_rL(%rsp)
    movsd   L_QpA+8(%rbp), %xmm0
    movsd   %xmm0, R_uL(%rsp)
    movsd   L_QpA+16(%rbp), %xmm0
    movsd   %xmm0, R_vL(%rsp)
    movsd   L_QpA+24(%rbp), %xmm0
    movsd   %xmm0, R_wL(%rsp)
    movsd   L_QpA+32(%rbp), %xmm0
    movsd   %xmm0, R_pL(%rsp)
    movsd   L_QpA+40(%rbp), %xmm0
    movsd   %xmm0, R_gL(%rsp)
    movsd   L_QpA+48(%rbp), %xmm0
    movsd   %xmm0, R_eL(%rsp)

    movsd   L_QmB+0(%rbp), %xmm0
    movsd   %xmm0, R_rR(%rsp)
    movsd   L_QmB+8(%rbp), %xmm0
    movsd   %xmm0, R_uR(%rsp)
    movsd   L_QmB+16(%rbp), %xmm0
    movsd   %xmm0, R_vR(%rsp)
    movsd   L_QmB+24(%rbp), %xmm0
    movsd   %xmm0, R_wR(%rsp)
    movsd   L_QmB+32(%rbp), %xmm0
    movsd   %xmm0, R_pR(%rsp)
    movsd   L_QmB+40(%rbp), %xmm0
    movsd   %xmm0, R_gR(%rsp)
    movsd   L_QmB+48(%rbp), %xmm0
    movsd   %xmm0, R_eR(%rsp)

    /* zero-flux check */
    movsd   L_tiny(%rbp), %xmm9
    xorpd   %xmm8, %xmm8
    xor     %r12d, %r12d

    movsd   R_rL(%rsp), %xmm0
    comisd  %xmm8, %xmm0
    jbe     .Lz1
    comisd  %xmm0, %xmm9
    jbe     .Lz1
    mov     $1, %r12d
.Lz1:
    movsd   R_pL(%rsp), %xmm0
    comisd  %xmm8, %xmm0
    jbe     .Lz2
    comisd  %xmm0, %xmm9
    jbe     .Lz2
    mov     $1, %r12d
.Lz2:
    movsd   R_rR(%rsp), %xmm0
    comisd  %xmm8, %xmm0
    jbe     .Lz3
    comisd  %xmm0, %xmm9
    jbe     .Lz3
    mov     $1, %r12d
.Lz3:
    movsd   R_pR(%rsp), %xmm0
    comisd  %xmm8, %xmm0
    jbe     .Lz4
    comisd  %xmm0, %xmm9
    jbe     .Lz4
    mov     $1, %r12d
.Lz4:
    test    %r12d, %r12d
    jnz     .Lzeroflux

    /* sound speeds */
    movsd   R_gL(%rsp), %xmm0
    mulsd   R_pL(%rsp), %xmm0
    divsd   R_rL(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, R_cL(%rsp)

    movsd   R_gR(%rsp), %xmm0
    mulsd   R_pR(%rsp), %xmm0
    divsd   R_rR(%rsp), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, R_cR(%rsp)

    movsd   R_uL(%rsp), %xmm0
    subsd   R_cL(%rsp), %xmm0
    movsd   R_uR(%rsp), %xmm1
    subsd   R_cR(%rsp), %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, R_SL(%rsp)

    movsd   R_uL(%rsp), %xmm0
    addsd   R_cL(%rsp), %xmm0
    movsd   R_uR(%rsp), %xmm1
    addsd   R_cR(%rsp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, R_SR(%rsp)

    /* E_L = 0.5*rho_L*(uL^2+vL^2+wL^2)+eps_L */
    movsd   R_uL(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   R_vL(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   R_wL(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   R_rL(%rsp), %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    addsd   R_eL(%rsp), %xmm0
    movsd   %xmm0, R_EL(%rsp)

    movsd   R_uR(%rsp), %xmm0
    mulsd   %xmm0, %xmm0
    movsd   R_vR(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    movsd   R_wR(%rsp), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   R_rR(%rsp), %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    addsd   R_eR(%rsp), %xmm0
    movsd   %xmm0, R_ER(%rsp)

    /* U_L, U_R */
    movsd   R_rL(%rsp), %xmm0
    movsd   %xmm0, R_UL+0(%rsp)
    movsd   R_rL(%rsp), %xmm0
    mulsd   R_uL(%rsp), %xmm0
    movsd   %xmm0, R_UL+8(%rsp)
    movsd   R_rL(%rsp), %xmm0
    mulsd   R_vL(%rsp), %xmm0
    movsd   %xmm0, R_UL+16(%rsp)
    movsd   R_rL(%rsp), %xmm0
    mulsd   R_wL(%rsp), %xmm0
    movsd   %xmm0, R_UL+24(%rsp)
    movsd   R_EL(%rsp), %xmm0
    movsd   %xmm0, R_UL+32(%rsp)

    movsd   R_rR(%rsp), %xmm0
    movsd   %xmm0, R_UR+0(%rsp)
    movsd   R_rR(%rsp), %xmm0
    mulsd   R_uR(%rsp), %xmm0
    movsd   %xmm0, R_UR+8(%rsp)
    movsd   R_rR(%rsp), %xmm0
    mulsd   R_vR(%rsp), %xmm0
    movsd   %xmm0, R_UR+16(%rsp)
    movsd   R_rR(%rsp), %xmm0
    mulsd   R_wR(%rsp), %xmm0
    movsd   %xmm0, R_UR+24(%rsp)
    movsd   R_ER(%rsp), %xmm0
    movsd   %xmm0, R_UR+32(%rsp)

    /* F_L, F_R */
    movsd   R_rL(%rsp), %xmm0
    mulsd   R_uL(%rsp), %xmm0
    movsd   %xmm0, R_FL+0(%rsp)
    movsd   R_rL(%rsp), %xmm0
    mulsd   R_uL(%rsp), %xmm0
    mulsd   R_uL(%rsp), %xmm0
    addsd   R_pL(%rsp), %xmm0
    movsd   %xmm0, R_FL+8(%rsp)
    movsd   R_rL(%rsp), %xmm0
    mulsd   R_uL(%rsp), %xmm0
    mulsd   R_vL(%rsp), %xmm0
    movsd   %xmm0, R_FL+16(%rsp)
    movsd   R_rL(%rsp), %xmm0
    mulsd   R_uL(%rsp), %xmm0
    mulsd   R_wL(%rsp), %xmm0
    movsd   %xmm0, R_FL+24(%rsp)
    movsd   R_EL(%rsp), %xmm0
    addsd   R_pL(%rsp), %xmm0
    mulsd   R_uL(%rsp), %xmm0
    movsd   %xmm0, R_FL+32(%rsp)

    movsd   R_rR(%rsp), %xmm0
    mulsd   R_uR(%rsp), %xmm0
    movsd   %xmm0, R_FR+0(%rsp)
    movsd   R_rR(%rsp), %xmm0
    mulsd   R_uR(%rsp), %xmm0
    mulsd   R_uR(%rsp), %xmm0
    addsd   R_pR(%rsp), %xmm0
    movsd   %xmm0, R_FR+8(%rsp)
    movsd   R_rR(%rsp), %xmm0
    mulsd   R_uR(%rsp), %xmm0
    mulsd   R_vR(%rsp), %xmm0
    movsd   %xmm0, R_FR+16(%rsp)
    movsd   R_rR(%rsp), %xmm0
    mulsd   R_uR(%rsp), %xmm0
    mulsd   R_wR(%rsp), %xmm0
    movsd   %xmm0, R_FR+24(%rsp)
    movsd   R_ER(%rsp), %xmm0
    addsd   R_pR(%rsp), %xmm0
    mulsd   R_uR(%rsp), %xmm0
    movsd   %xmm0, R_FR+32(%rsp)

    /* q* */
    movsd   R_SR(%rsp), %xmm0
    subsd   R_uR(%rsp), %xmm0          /* SR-uR */
    movsd   %xmm0, %xmm1
    mulsd   R_uR(%rsp), %xmm1
    mulsd   R_rR(%rsp), %xmm1           /* rhoR*uR*(SR-uR) */

    movsd   R_SL(%rsp), %xmm2
    subsd   R_uL(%rsp), %xmm2          /* SL-uL */
    movsd   %xmm2, %xmm3
    mulsd   R_uL(%rsp), %xmm3
    mulsd   R_rL(%rsp), %xmm3           /* rhoL*uL*(SL-uL) */

    movsd   %xmm1, %xmm4
    subsd   %xmm3, %xmm4
    addsd   R_pL(%rsp), %xmm4
    subsd   R_pR(%rsp), %xmm4           /* numerator */

    movsd   R_rR(%rsp), %xmm5
    mulsd   %xmm0, %xmm5                /* rhoR*(SR-uR) */
    movsd   R_rL(%rsp), %xmm6
    mulsd   %xmm2, %xmm6                /* rhoL*(SL-uL) */
    subsd   %xmm6, %xmm5                /* denominator */

    movsd   %xmm4, %xmm0
    divsd   %xmm5, %xmm0
    movsd   %xmm0, R_qs(%rsp)           /* q* */

    /* p* = rhoL*(SL-uL)*(q*-uL) + pL */
    movsd   R_qs(%rsp), %xmm0
    subsd   R_uL(%rsp), %xmm0
    mulsd   %xmm2, %xmm0                /* NL*(q*-uL), NL = SL-uL */
    mulsd   R_rL(%rsp), %xmm0
    addsd   R_pL(%rsp), %xmm0
    movsd   %xmm0, R_pstar(%rsp)

    /* U*_L: N_L = SL-uL, D_L = SL-q* */
    movsd   R_SL(%rsp), %xmm0
    subsd   R_uL(%rsp), %xmm0            /* N_L */
    movsd   R_SL(%rsp), %xmm1
    subsd   R_qs(%rsp), %xmm1            /* D_L */

    movsd   R_rL(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2                 /* rhoL*NL/DL */
    movsd   %xmm2, R_USL+0(%rsp)

    movsd   %xmm2, %xmm3
    mulsd   R_qs(%rsp), %xmm3
    movsd   %xmm3, R_USL+8(%rsp)

    movsd   R_rL(%rsp), %xmm3
    mulsd   R_vL(%rsp), %xmm3
    mulsd   %xmm0, %xmm3
    divsd   %xmm1, %xmm3
    movsd   %xmm3, R_USL+16(%rsp)

    movsd   R_rL(%rsp), %xmm3
    mulsd   R_wL(%rsp), %xmm3
    mulsd   %xmm0, %xmm3
    divsd   %xmm1, %xmm3
    movsd   %xmm3, R_USL+24(%rsp)

    movsd   R_EL(%rsp), %xmm3
    mulsd   %xmm0, %xmm3
    movsd   R_pstar(%rsp), %xmm4
    mulsd   R_qs(%rsp), %xmm4
    addsd   %xmm4, %xmm3
    movsd   R_pL(%rsp), %xmm4
    mulsd   R_uL(%rsp), %xmm4
    subsd   %xmm4, %xmm3
    divsd   %xmm1, %xmm3
    movsd   %xmm3, R_USL+32(%rsp)

    /* U*_R: N_R = SR-uR, D_R = SR-q* */
    movsd   R_SR(%rsp), %xmm0
    subsd   R_uR(%rsp), %xmm0
    movsd   R_SR(%rsp), %xmm1
    subsd   R_qs(%rsp), %xmm1

    movsd   R_rR(%rsp), %xmm2
    mulsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2
    movsd   %xmm2, R_USR+0(%rsp)

    movsd   %xmm2, %xmm3
    mulsd   R_qs(%rsp), %xmm3
    movsd   %xmm3, R_USR+8(%rsp)

    movsd   R_rR(%rsp), %xmm3
    mulsd   R_vR(%rsp), %xmm3
    mulsd   %xmm0, %xmm3
    divsd   %xmm1, %xmm3
    movsd   %xmm3, R_USR+16(%rsp)

    movsd   R_rR(%rsp), %xmm3
    mulsd   R_wR(%rsp), %xmm3
    mulsd   %xmm0, %xmm3
    divsd   %xmm1, %xmm3
    movsd   %xmm3, R_USR+24(%rsp)

    movsd   R_ER(%rsp), %xmm3
    mulsd   %xmm0, %xmm3
    movsd   R_pstar(%rsp), %xmm4
    mulsd   R_qs(%rsp), %xmm4
    addsd   %xmm4, %xmm3
    movsd   R_pR(%rsp), %xmm4
    mulsd   R_uR(%rsp), %xmm4
    subsd   %xmm4, %xmm3
    divsd   %xmm1, %xmm3
    movsd   %xmm3, R_USR+32(%rsp)

    mov     L_hybrid(%rbp), %rax
    test    %rax, %rax
    jz      .Lnothybrid
    mov     L_H(%rbp), %rax
    test    %rax, %rax
    jz      .Lnothybrid
    jmp     .Lhybrid_branch

.Lnothybrid:
    /* standard HLLC-like branching */
    movsd   R_SL(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    jb      .Lsl_neg
    /* F = F_L */
    mov     $0, %r13
    jmp     .Lstore_choice
.Lsl_neg:
    movsd   R_qs(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .Lqs_neg
    /* F = F_L + S_L*(U*_L - U_L) */
    mov     $1, %r13
    jmp     .Lstore_choice
.Lqs_neg:
    movsd   R_SR(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jae     .Lsr_nonneg
    /* F = F_R */
    mov     $3, %r13
    jmp     .Lstore_choice
.Lsr_nonneg:
    /* F = F_R + S_R*(U*_R - U_R) */
    mov     $2, %r13
    jmp     .Lstore_choice

.Lhybrid_branch:
    movsd   R_SL(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    ja      .Lhyb_FL
    movsd   R_SR(%rsp), %xmm0
    comisd  %xmm1, %xmm0
    jb      .Lhyb_FR
    mov     $4, %r13
    jmp     .Lstore_choice
.Lhyb_FL:
    mov     $0, %r13
    jmp     .Lstore_choice
.Lhyb_FR:
    mov     $3, %r13
    jmp     .Lstore_choice

.Lstore_choice:
    mov     L_flux(%rbp), %rbx
    mov     R_f(%rsp), %rax
    imul    $5, %rax, %rax
    lea     (%rbx,%rax,8), %r14          /* output ptr */

    cmp     $0, %r13
    je      .Lout_FL
    cmp     $1, %r13
    je      .Lout_FLstar
    cmp     $2, %r13
    je      .Lout_FRstar
    cmp     $3, %r13
    je      .Lout_FR
    jmp     .Lout_hllc

.Lout_FL:
    mov     $0, %ecx
.Lcopy_FL:
    cmp     $5, %ecx
    jge     .Lrf_visc_jump
    movsd   R_FL(%rsp,%rcx,8), %xmm0
    movsd   %xmm0, (%r14,%rcx,8)
    inc     %ecx
    jmp     .Lcopy_FL

.Lout_FR:
    mov     $0, %ecx
.Lcopy_FR:
    cmp     $5, %ecx
    jge     .Lrf_visc_jump
    movsd   R_FR(%rsp,%rcx,8), %xmm0
    movsd   %xmm0, (%r14,%rcx,8)
    inc     %ecx
    jmp     .Lcopy_FR

.Lout_FLstar:
    mov     $0, %ecx
.Lcopy_FLs:
    cmp     $5, %ecx
    jge     .Lrf_visc_jump
    movsd   R_FL(%rsp,%rcx,8), %xmm0
    movsd   R_USL(%rsp,%rcx,8), %xmm1
    movsd   R_UL(%rsp,%rcx,8), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   R_SL(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r14,%rcx,8)
    inc     %ecx
    jmp     .Lcopy_FLs

.Lout_FRstar:
    mov     $0, %ecx
.Lcopy_FRs:
    cmp     $5, %ecx
    jge     .Lrf_visc_jump
    movsd   R_FR(%rsp,%rcx,8), %xmm0
    movsd   R_USR(%rsp,%rcx,8), %xmm1
    movsd   R_UR(%rsp,%rcx,8), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   R_SR(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r14,%rcx,8)
    inc     %ecx
    jmp     .Lcopy_FRs

.Lout_hllc:
    /* (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd   R_SR(%rsp), %xmm10
    movsd   R_SL(%rsp), %xmm11
    movsd   %xmm10, %xmm12
    subsd   %xmm11, %xmm12               /* SR-SL */
    mov     $0, %ecx
.Lcopy_hllc:
    cmp     $5, %ecx
    jge     .Lrf_visc_jump
    movsd   R_FL(%rsp,%rcx,8), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   R_FR(%rsp,%rcx,8), %xmm1
    mulsd   %xmm11, %xmm1
    subsd   %xmm1, %xmm0
    movsd   R_UR(%rsp,%rcx,8), %xmm2
    movsd   R_UL(%rsp,%rcx,8), %xmm3
    subsd   %xmm3, %xmm2
    mulsd   %xmm10, %xmm2
    mulsd   %xmm11, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm12, %xmm0
    movsd   %xmm0, (%r14,%rcx,8)
    inc     %ecx
    jmp     .Lcopy_hllc

.Lzeroflux:
    mov     L_flux(%rbp), %rbx
    mov     R_f(%rsp), %rax
    imul    $5, %rax, %rax
    lea     (%rbx,%rax,8), %r14
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, 0(%r14)
    movsd   %xmm0, 8(%r14)
    movsd   %xmm0, 16(%r14)
    movsd   %xmm0, 24(%r14)
    movsd   %xmm0, 32(%r14)

.Lrf_visc_jump:
    add     $512, %rsp
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
.size riemann_face, .-riemann_face

/* ===================== add_visc(f) ===================== */
.type add_visc,@function
add_visc:
    push    %rbx
    sub     $8, %rsp

    mov     L_q(%rbp), %rbx
    mov     L_A(%rbp), %rax
    lea     3(%rax), %rcx
    imul    $7, %rcx, %rcx
    lea     (%rbx,%rcx,8), %r8

    mov     L_B(%rbp), %rax
    lea     3(%rax), %rcx
    imul    $7, %rcx, %rcx
    lea     (%rbx,%rcx,8), %r9

    movsd   0(%r8), %xmm0
    movsd   8(%r8), %xmm1
    movsd   16(%r8), %xmm2
    movsd   24(%r8), %xmm3
    movsd   48(%r8), %xmm4

    movsd   0(%r9), %xmm5
    movsd   8(%r9), %xmm6
    movsd   16(%r9), %xmm7
    movsd   24(%r9), %xmm8
    movsd   48(%r9), %xmm9

    movsd   %xmm1, %xmm10
    subsd   %xmm6, %xmm10
    xorpd   %xmm11, %xmm11
    maxsd   %xmm11, %xmm10
    mulsd   L_cvisc(%rbp), %xmm10     /* nu */

    movsd   %xmm1, %xmm12
    mulsd   %xmm1, %xmm12
    movsd   %xmm2, %xmm13
    mulsd   %xmm2, %xmm13
    addsd   %xmm13, %xmm12
    movsd   %xmm3, %xmm13
    mulsd   %xmm3, %xmm13
    addsd   %xmm13, %xmm12
    mulsd   %xmm0, %xmm12
    mulsd   .Lhalf(%rip), %xmm12
    addsd   %xmm4, %xmm12            /* E^v_A */

    movsd   %xmm6, %xmm13
    mulsd   %xmm6, %xmm13
    movsd   %xmm7, %xmm14
    mulsd   %xmm7, %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm8, %xmm14
    mulsd   %xmm8, %xmm14
    addsd   %xmm14, %xmm13
    mulsd   %xmm5, %xmm13
    mulsd   .Lhalf(%rip), %xmm13
    addsd   %xmm9, %xmm13            /* E^v_B */

    mov     L_flux(%rbp), %rbx
    mov     %rdi, %rax
    imul    $5, %rax, %rax
    lea     (%rbx,%rax,8), %rbx

    movsd   %xmm0, %xmm14
    subsd   %xmm5, %xmm14
    mulsd   %xmm10, %xmm14
    movsd   0(%rbx), %xmm15
    addsd   %xmm14, %xmm15
    movsd   %xmm15, 0(%rbx)

    movsd   %xmm0, %xmm14
    mulsd   %xmm1, %xmm14
    movsd   %xmm5, %xmm15
    mulsd   %xmm6, %xmm15
    subsd   %xmm15, %xmm14
    mulsd   %xmm10, %xmm14
    movsd   8(%rbx), %xmm15
    addsd   %xmm14, %xmm15
    movsd   %xmm15, 8(%rbx)

    movsd   %xmm0, %xmm14
    mulsd   %xmm2, %xmm14
    movsd   %xmm5, %xmm15
    mulsd   %xmm7, %xmm15
    subsd   %xmm15, %xmm14
    mulsd   %xmm10, %xmm14
    movsd   16(%rbx), %xmm15
    addsd   %xmm14, %xmm15
    movsd   %xmm15, 16(%rbx)

    movsd   %xmm0, %xmm14
    mulsd   %xmm3, %xmm14
    movsd   %xmm5, %xmm15
    mulsd   %xmm8, %xmm15
    subsd   %xmm15, %xmm14
    mulsd   %xmm10, %xmm14
    movsd   24(%rbx), %xmm15
    addsd   %xmm14, %xmm15
    movsd   %xmm15, 24(%rbx)

    movsd   %xmm12, %xmm14
    subsd   %xmm13, %xmm14
    mulsd   %xmm10, %xmm14
    movsd   32(%rbx), %xmm15
    addsd   %xmm14, %xmm15
    movsd   %xmm15, 32(%rbx)

    add     $8, %rsp
    pop     %rbx
    ret
.size add_visc, .-add_visc

.section .rodata
.align 16
.Leta:         .double 1.0e-99
.Lzero:        .double 0.0
.Lone:         .double 1.0
.Lhalf:        .double 0.5
.Lquarter:     .double 0.25
.Lfour:        .double 4.0
.Lthreec:      .double 3.0
.Lc085:        .double 0.85
.Lc075:        .double 0.75
.Linv010:      .double 10.0
.Linv05:       .double 2.0
.Lthirteen12:  .double 1.0833333333333333
.Leps36:       .double 1.0e-36
.Lg_p0:        .double 0.1
.Lg_p1:        .double 0.6
.Lg_p2:        .double 0.3
.Lg_m0:        .double 0.3
.Lg_m1:        .double 0.6
.Lg_m2:        .double 0.1
.Lthird:       .double 0.3333333333333333
.Lsixth:       .double 0.16666666666666666
.Lseven6:      .double 1.1666666666666667
.Leleven6:     .double 1.8333333333333333
.Lfive6:       .double 0.8333333333333334
