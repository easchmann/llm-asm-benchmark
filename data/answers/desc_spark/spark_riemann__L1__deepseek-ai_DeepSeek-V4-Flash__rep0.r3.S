    .text
    .globl  spark_riemann

# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
# rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux

spark_riemann:
    push    %rbp
    movq    %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $584, %rsp        # increase buffer for spills

    # Save arguments in callee-saved registers
    movq    %rdi, %r12        # n
    movq    %rsi, %r13        # qm
    movq    %rdx, %r14        # qp
    movq    %rcx, %r15        # shock
    movq    %r8, %rbx         # hybrid
    movsd   %xmm0, -8(%rbp)   # tiny
    movq    %r9, -16(%rbp)    # flux

    xorl    %r8d, %r8d        # f = 0

    jmp     .Lloop_cond

.Lloop_start:
    # Load left state: qp[7*f]
    movq    %r8, %rax
    imulq   $56, %rax
    leaq    (%r14,%rax), %r9
    # Load right state: qm[7*(f+1)]
    leaq    56(%rax), %rdx
    leaq    (%r13,%rdx), %r10

    # Copy left state to stack (0..56)
    leaq    (%rsp), %rdi
    movl    $7, %ecx
.LcopyL:
    movsd   (%r9), %xmm1
    movsd   %xmm1, (%rdi)
    addq    $8, %r9
    addq    $8, %rdi
    decl    %ecx
    jnz     .LcopyL

    # Copy right state to stack (64..120)
    leaq    64(%rsp), %rdi
    movl    $7, %ecx
.LcopyR:
    movsd   (%r10), %xmm1
    movsd   %xmm1, (%rdi)
    addq    $8, %r10
    addq    $8, %rdi
    decl    %ecx
    jnz     .LcopyR

    # --- tiny check ---
    movsd   -8(%rbp), %xmm6   # tiny
    xorpd   %xmm1, %xmm1

    # left rho
    movsd   (%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     .Lcheck_right_rho
    ucomisd %xmm6, %xmm0
    jb      .Lzero_flux
.Lcheck_right_rho:
    movsd   64(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     .Lcheck_left_p
    ucomisd %xmm6, %xmm0
    jb      .Lzero_flux
.Lcheck_left_p:
    movsd   32(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     .Lcheck_right_p
    ucomisd %xmm6, %xmm0
    jb      .Lzero_flux
.Lcheck_right_p:
    movsd   96(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jbe     .Lno_zero
    ucomisd %xmm6, %xmm0
    jae     .Lno_zero

.Lzero_flux:
    movq    -16(%rbp), %rax
    movq    %r8, %rdx
    imulq   $40, %rdx
    leaq    (%rax,%rdx), %rdi
    xorpd   %xmm0, %xmm0
    movl    $5, %ecx
.Lzero5:
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    decl    %ecx
    jnz     .Lzero5
    jmp     .Lnext_face

.Lno_zero:
    # ------------------ sound speeds ------------------
    movsd   (%rsp), %xmm0
    movsd   32(%rsp), %xmm1
    movsd   40(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    sqrtsd  %xmm2, %xmm3        # c_L

    movsd   64(%rsp), %xmm0
    movsd   96(%rsp), %xmm1
    movsd   104(%rsp), %xmm2
    mulsd   %xmm1, %xmm2
    divsd   %xmm0, %xmm2
    sqrtsd  %xmm2, %xmm4        # c_R

    movsd   8(%rsp), %xmm5      # u_L
    movsd   72(%rsp), %xmm6     # u_R

    movsd   %xmm5, %xmm7
    subsd   %xmm3, %xmm7        # uL-cL
    movsd   %xmm6, %xmm8
    subsd   %xmm4, %xmm8        # uR-cR
    minsd   %xmm8, %xmm7
    movsd   %xmm7, 128(%rsp)    # SL

    movsd   %xmm5, %xmm8
    addsd   %xmm3, %xmm8        # uL+cL
    movsd   %xmm6, %xmm9
    addsd   %xmm4, %xmm9        # uR+cR
    maxsd   %xmm9, %xmm8
    movsd   %xmm8, 136(%rsp)    # SR

    # ------------------ left conserved & flux ------------------
    movsd   (%rsp), %xmm10      # rho_L
    movsd   8(%rsp), %xmm11     # u_L
    movsd   16(%rsp), %xmm12    # v_L
    movsd   24(%rsp), %xmm13    # w_L
    movsd   32(%rsp), %xmm14    # p_L
    movsd   48(%rsp), %xmm15    # re_L

    # E_L = 0.5*rho*(u^2+v^2+w^2)+re
    movsd   %xmm11, %xmm0
    mulsd   %xmm11, %xmm0
    movsd   %xmm12, %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm13, %xmm1
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm10, %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    addsd   %xmm15, %xmm0        # E_L

    movsd   %xmm10, 144(%rsp)
    movsd   %xmm11, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 152(%rsp)
    movsd   %xmm12, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 160(%rsp)
    movsd   %xmm13, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 168(%rsp)
    movsd   %xmm0, 176(%rsp)    # U_L[4]

    # F_L
    movsd   %xmm11, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 192(%rsp)
    movsd   %xmm11, %xmm2
    mulsd   %xmm11, %xmm2
    mulsd   %xmm10, %xmm2
    addsd   %xmm14, %xmm2
    movsd   %xmm2, 200(%rsp)
    movsd   %xmm10, %xmm2
    mulsd   %xmm11, %xmm2
    mulsd   %xmm12, %xmm2
    movsd   %xmm2, 208(%rsp)
    movsd   %xmm10, %xmm2
    mulsd   %xmm11, %xmm2
    mulsd   %xmm13, %xmm2
    movsd   %xmm2, 216(%rsp)
    movsd   %xmm0, %xmm2
    addsd   %xmm14, %xmm2
    mulsd   %xmm11, %xmm2
    movsd   %xmm2, 224(%rsp)

    # ------------------ right conserved & flux ------------------
    movsd   64(%rsp), %xmm10
    movsd   72(%rsp), %xmm11
    movsd   80(%rsp), %xmm12
    movsd   88(%rsp), %xmm13
    movsd   96(%rsp), %xmm14
    movsd   112(%rsp), %xmm15

    movsd   %xmm11, %xmm0
    mulsd   %xmm11, %xmm0
    movsd   %xmm12, %xmm1
    mulsd   %xmm12, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm13, %xmm1
    mulsd   %xmm13, %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm10, %xmm0
    mulsd   .Lhalf(%rip), %xmm0
    addsd   %xmm15, %xmm0        # E_R

    movsd   %xmm10, 256(%rsp)
    movsd   %xmm11, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 264(%rsp)
    movsd   %xmm12, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 272(%rsp)
    movsd   %xmm13, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 280(%rsp)
    movsd   %xmm0, 288(%rsp)

    movsd   %xmm11, %xmm1
    mulsd   %xmm10, %xmm1
    movsd   %xmm1, 304(%rsp)
    movsd   %xmm11, %xmm2
    mulsd   %xmm11, %xmm2
    mulsd   %xmm10, %xmm2
    addsd   %xmm14, %xmm2
    movsd   %xmm2, 312(%rsp)
    movsd   %xmm10, %xmm2
    mulsd   %xmm11, %xmm2
    mulsd   %xmm12, %xmm2
    movsd   %xmm2, 320(%rsp)
    movsd   %xmm10, %xmm2
    mulsd   %xmm11, %xmm2
    mulsd   %xmm13, %xmm2
    movsd   %xmm2, 328(%rsp)
    movsd   %xmm0, %xmm2
    addsd   %xmm14, %xmm2
    mulsd   %xmm11, %xmm2
    movsd   %xmm2, 336(%rsp)

    # ------------------ choose HLLE or HLLC ------------------
    testq   %rbx, %rbx
    jz      .Luse_HLLC

    # shock[f-1] or shock[f]
    movq    %r8, %rax
    decq    %rax
    movq    (%r15,%rax,8), %rax
    testq   %rax, %rax
    jnz     .Luse_HLLE
    movq    %r8, %rax
    movq    (%r15,%rax,8), %rax
    testq   %rax, %rax
    jnz     .Luse_HLLE
    jmp     .Luse_HLLC

.Luse_HLLE:
    # HLLE: if SL > 0 => FL; elif SR < 0 => FR; else weighted
    movsd   128(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .Lcopy_FL_HLLE
    movsd   136(%rsp), %xmm0
    ucomisd %xmm1, %xmm0
    jb      .Lcopy_FR_HLLE

    # weighted
    movsd   128(%rsp), %xmm0   # SL
    movsd   136(%rsp), %xmm1   # SR
    movsd   %xmm1, %xmm3
    mulsd   %xmm0, %xmm3       # SR*SL

    movq    -16(%rbp), %rax
    movq    %r8, %rdx
    imulq   $40, %rdx
    leaq    (%rax,%rdx), %rdi

    xorl    %ecx, %ecx
.LHLLE_loop:
    movsd   192(%rsp,%rcx,8), %xmm4
    movsd   304(%rsp,%rcx,8), %xmm5
    mulsd   %xmm1, %xmm4
    mulsd   %xmm0, %xmm5
    subsd   %xmm5, %xmm4
    movsd   256(%rsp,%rcx,8), %xmm6
    movsd   144(%rsp,%rcx,8), %xmm7
    subsd   %xmm7, %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm1, %xmm7
    subsd   %xmm0, %xmm7
    divsd   %xmm7, %xmm6
    movsd   %xmm6, (%rdi)
    addq    $8, %rdi
    incq    %rcx
    cmpq    $5, %rcx
    jl      .LHLLE_loop
    jmp     .Lnext_face

.Lcopy_FL_HLLE:
    movq    -16(%rbp), %rax
    movq    %r8, %rdx
    imulq   $40, %rdx
    leaq    (%rax,%rdx), %rdi
    leaq    192(%rsp), %rsi
    movl    $5, %ecx
.Lcopy_FLH:
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decl    %ecx
    jnz     .Lcopy_FLH
    jmp     .Lnext_face

.Lcopy_FR_HLLE:
    movq    -16(%rbp), %rax
    movq    %r8, %rdx
    imulq   $40, %rdx
    leaq    (%rax,%rdx), %rdi
    leaq    304(%rsp), %rsi
    movl    $5, %ecx
.Lcopy_FRH:
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decl    %ecx
    jnz     .Lcopy_FRH
    jmp     .Lnext_face

.Luse_HLLC:
    # HLLC
    movsd   128(%rsp), %xmm7   # SL
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm7
    jae     .Lcopy_FL_HLLC

    # Compute qs
    movsd   128(%rsp), %xmm0
    movsd   136(%rsp), %xmm1
    movsd   8(%rsp), %xmm2     # u_L
    movsd   72(%rsp), %xmm3    # u_R
    movsd   (%rsp), %xmm4      # rho_L
    movsd   64(%rsp), %xmm5    # rho_R

    # numerator
    movsd   %xmm3, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm6

    movsd   %xmm2, %xmm7
    mulsd   %xmm4, %xmm7
    movsd   %xmm0, %xmm8
    subsd   %xmm2, %xmm8
    mulsd   %xmm8, %xmm7
    subsd   %xmm7, %xmm6
    movsd   32(%rsp), %xmm7
    addsd   %xmm7, %xmm6
    movsd   96(%rsp), %xmm7
    subsd   %xmm7, %xmm6

    # denominator
    movsd   %xmm5, %xmm7
    movsd   %xmm1, %xmm8
    subsd   %xmm3, %xmm8
    mulsd   %xmm8, %xmm7
    movsd   %xmm4, %xmm8
    movsd   %xmm0, %xmm9
    subsd   %xmm2, %xmm9
    mulsd   %xmm9, %xmm8
    subsd   %xmm8, %xmm7
    divsd   %xmm7, %xmm6       # qs
    movsd   %xmm6, 344(%rsp)

    # ps
    movsd   %xmm0, %xmm7
    subsd   %xmm2, %xmm7       # SL-uL
    mulsd   %xmm4, %xmm7
    movsd   %xmm6, %xmm8
    subsd   %xmm2, %xmm8       # qs-uL
    mulsd   %xmm8, %xmm7
    addsd   32(%rsp), %xmm7    # +pL
    movsd   %xmm7, 352(%rsp)   # ps

    # branch on qs
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm6
    jge     .LK_is_L

    movsd   136(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jl      .Lcopy_FR_HLLC

    # K=R, S=SR
    leaq    64(%rsp), %rsi
    movsd   136(%rsp), %xmm13
    jmp     .Lhave_Kval

.LK_is_L:
    leaq    (%rsp), %rsi
    movsd   128(%rsp), %xmm13
    jmp     .Lhave_Kval

.Lcopy_FR_HLLC:
    movq    -16(%rbp), %rax
    movq    %r8, %rdx
    imulq   $40, %rdx
    leaq    (%rax,%rdx), %rdi
    leaq    304(%rsp), %rsi
    movl    $5, %ecx
.Lcopy_FRH2:
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decl    %ecx
    jnz     .Lcopy_FRH2
    jmp     .Lnext_face

.Lcopy_FL_HLLC:
    movq    -16(%rbp), %rax
    movq    %r8, %rdx
    imulq   $40, %rdx
    leaq    (%rax,%rdx), %rdi
    leaq    192(%rsp), %rsi
    movl    $5, %ecx
.Lcopy_FLH2:
    movsd   (%rsi), %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decl    %ecx
    jnz     .Lcopy_FLH2
    jmp     .Lnext_face

.Lhave_Kval:
    # rsi = state pointer (L or R), xmm13 = S
    movsd   344(%rsp), %xmm6   # qs
    movsd   352(%rsp), %xmm7   # ps

    movsd   (%rsi), %xmm10     # rho_K
    movsd   8(%rsi), %xmm11    # u_K
    movsd   16(%rsi), %xmm12   # v_K
    movsd   24(%rsi), %xmm9    # w_K
    movsd   32(%rsi), %xmm14   # p_K
    movsd   48(%rsi), %xmm15   # re_K

    # S-u_K
    movsd   %xmm13, %xmm8
    movsd   %xmm8, %xmm0
    subsd   %xmm11, %xmm0      # S-u
    mulsd   %xmm10, %xmm1      # rho*(S-u)   (xmm1 = rho*(S-u))
    # Use a scratch register for rho*(S-u)
    movsd   %xmm1, %xmm3       # rho*(S-u)

    # d = S-qs
    movsd   %xmm8, %xmm2
    subsd   %xmm6, %xmm2       # d = S-qs

    # Us_1 = rho*(S-u)/d
    divsd   %xmm2, %xmm3       # Us_1
    movsd   %xmm3, 368(%rsp)

    # Us_2 = Us_1 * qs
    movsd   %xmm3, %xmm4
    mulsd   %xmm6, %xmm4
    movsd   %xmm4, 376(%rsp)

    # Us_3 = rho*v_K*(S-u)/d
    movsd   %xmm1, %xmm4
    divsd   %xmm2, %xmm4
    mulsd   %xmm12, %xmm4
    movsd   %xmm4, 384(%rsp)

    # Us_4 = rho*w_K*(S-u)/d
    movsd   %xmm1, %xmm4
    divsd   %xmm2, %xmm4
    mulsd   %xmm9, %xmm4
    movsd   %xmm4, 392(%rsp)

    # Us_5 = E_K*(S-u)/d + (ps*qs - p_K*u_K)/d
    movsd   %xmm15, %xmm4
    mulsd   %xmm0, %xmm4       # E*(S-u)
    divsd   %xmm2, %xmm4
    movsd   %xmm7, %xmm5
    mulsd   %xmm6, %xmm5       # ps*qs
    movsd   %xmm14, %xmm9
    mulsd   %xmm11, %xmm9
    subsd   %xmm9, %xmm5
    divsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, 400(%rsp)

    # determine base pointers for U_K and F_K
    leaq    (%rsp), %rax
    cmpq    %rax, %rsi
    je      .Lside_L
    leaq    256(%rsp), %rbx    # U_R
    leaq    304(%rsp), %rcx    # F_R
    jmp     .Lhave_base
.Lside_L:
    leaq    144(%rsp), %rbx    # U_L
    leaq    192(%rsp), %rcx    # F_L
.Lhave_base:

    movq    -16(%rbp), %rax
    movq    %r8, %rdx
    imulq   $40, %rdx
    leaq    (%rax,%rdx), %rdi

    # 5 components, output[i] = F_K[i] + S*(Us[i]-U_K[i])
    movsd   (%rbx), %xmm0
    movsd   368(%rsp), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm8, %xmm1
    movsd   (%rcx), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi)

    movsd   8(%rbx), %xmm0
    movsd   376(%rsp), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm8, %xmm1
    movsd   8(%rcx), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 8(%rdi)

    movsd   16(%rbx), %xmm0
    movsd   384(%rsp), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm8, %xmm1
    movsd   16(%rcx), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 16(%rdi)

    movsd   24(%rbx), %xmm0
    movsd   392(%rsp), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm8, %xmm1
    movsd   24(%rcx), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 24(%rdi)

    movsd   32(%rbx), %xmm0
    movsd   400(%rsp), %xmm1
    subsd   %xmm0, %xmm1
    mulsd   %xmm8, %xmm1
    movsd   32(%rcx), %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%rdi)

    jmp     .Lnext_face

.Lnext_face:
    incq    %r8

.Lloop_cond:
    cmpq    %r12, %r8
    jl      .Lloop_start

    # Epilogue
    addq    $584, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
.Lhalf:
    .double 0.5

    .end
