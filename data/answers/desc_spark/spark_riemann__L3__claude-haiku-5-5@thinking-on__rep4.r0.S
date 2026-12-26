# spark_riemann: HLLC / HLLE (hybrid) Riemann solver, x86-64 SysV, GNU as (AT&T)
#
# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
#
#   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function

# ---- stack frame layout (byte offsets from rsp) ----
        .equ    HYB,   0          # hybrid flag (64-bit)
        .equ    TINY,  8          # tiny
        .equ    HALF,  16         # 0.5
        .equ    RL,    24         # left state  (r,u,v,w,p,g,e) : 24..71
        .equ    RR,    80         # right state (r,u,v,w,p,g,e) : 80..127
        .equ    CL,    136        # left sound speed
        .equ    CR,    144        # right sound speed
        .equ    EL,    152        # left total energy
        .equ    ER,    160        # right total energy
        .equ    SLS,   168        # SL
        .equ    SRS,   176        # SR
        .equ    FLB,   184        # left physical flux  [5]  184..223
        .equ    FRB,   224        # right physical flux [5]  224..263
        .equ    ULB,   264        # left conserved      [5]  264..303
        .equ    URB,   304        # right conserved     [5]  304..343
        .equ    QS,    344        # contact speed
        .equ    PS,    352        # contact pressure
        .equ    FRAME, 392        # keeps rsp 16-byte aligned after 6 pushes

# ---- zero-flux test: flux is zero if 0 < X < tiny ----
# requires xmm1 = tiny, xmm2 = 0.0
        .macro CHKZ P_X
        movsd   (\P_X)(%rsp), %xmm0
        ucomisd %xmm2, %xmm0
        jbe     1f
        ucomisd %xmm0, %xmm1
        ja      .Lzero
1:
        .endm

# ---- per-side sound speed and total energy ----
#   P_B: side base (RL or RR), P_C: sound-speed slot, P_E: energy slot
        .macro SIDE P_B, P_C, P_E
        movsd   (\P_B+40)(%rsp), %xmm0      # gamma
        mulsd   (\P_B+32)(%rsp), %xmm0      # gamma*p
        divsd   (\P_B)(%rsp), %xmm0         # gamma*p/rho
        sqrtsd  %xmm0, %xmm0
        movsd   %xmm0, (\P_C)(%rsp)         # c
        movsd   (\P_B+8)(%rsp), %xmm1       # u
        mulsd   %xmm1, %xmm1
        movsd   (\P_B+16)(%rsp), %xmm2      # v
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1
        movsd   (\P_B+24)(%rsp), %xmm2      # w
        mulsd   %xmm2, %xmm2
        addsd   %xmm2, %xmm1                # u^2+v^2+w^2
        mulsd   (\P_B)(%rsp), %xmm1         # rho*q2
        mulsd   HALF(%rsp), %xmm1           # 0.5*rho*q2
        addsd   (\P_B+48)(%rsp), %xmm1      # + internal energy
        movsd   %xmm1, (\P_E)(%rsp)         # E
        .endm

# ---- conserved (U) and physical flux (F) vectors of one side ----
#   P_B: side base, P_E: energy slot, P_U: U base, P_F: F base
        .macro SIDEFLUX P_B, P_E, P_U, P_F
        movsd   (\P_B)(%rsp), %xmm0         # rho
        movsd   (\P_B+8)(%rsp), %xmm1       # u
        movsd   (\P_B+16)(%rsp), %xmm2      # v
        movsd   (\P_B+24)(%rsp), %xmm3      # w
        movsd   (\P_B+32)(%rsp), %xmm4      # p
        movsd   (\P_E)(%rsp), %xmm5         # E
        movsd   %xmm0, (\P_U)(%rsp)         # U0 = rho
        movsd   %xmm0, %xmm6
        mulsd   %xmm1, %xmm6                # rho*u
        movsd   %xmm6, (\P_U+8)(%rsp)       # U1
        movsd   %xmm6, (\P_F)(%rsp)         # F0 = rho*u
        movsd   %xmm6, %xmm7
        mulsd   %xmm1, %xmm7                # rho*u*u
        addsd   %xmm4, %xmm7                # + p
        movsd   %xmm7, (\P_F+8)(%rsp)       # F1
        movsd   %xmm0, %xmm7
        mulsd   %xmm2, %xmm7                # rho*v
        movsd   %xmm7, (\P_U+16)(%rsp)      # U2
        mulsd   %xmm1, %xmm7                # rho*v*u
        movsd   %xmm7, (\P_F+16)(%rsp)      # F2
        movsd   %xmm0, %xmm7
        mulsd   %xmm3, %xmm7                # rho*w
        movsd   %xmm7, (\P_U+24)(%rsp)      # U3
        mulsd   %xmm1, %xmm7                # rho*w*u
        movsd   %xmm7, (\P_F+24)(%rsp)      # F3
        movsd   %xmm5, (\P_U+32)(%rsp)      # U4 = E
        movsd   %xmm5, %xmm7
        addsd   %xmm4, %xmm7                # E+p
        mulsd   %xmm1, %xmm7                # (E+p)*u
        movsd   %xmm7, (\P_F+32)(%rsp)      # F4
        .endm

# ---- HLLC flux for one side with wave speed S ----
#   P_B: side base, P_E: energy slot, P_U: U base, P_F: F base, P_S: S slot
#   Stores the 5 flux components to (%rdi).
        .macro HLLC_SIDE P_B, P_E, P_U, P_F, P_S
        movsd   (\P_S)(%rsp), %xmm8         # S
        movsd   QS(%rsp), %xmm9             # qs
        movsd   %xmm8, %xmm10
        subsd   %xmm9, %xmm10               # S - qs
        movsd   %xmm8, %xmm11
        subsd   (\P_B+8)(%rsp), %xmm11      # S - u
        divsd   %xmm10, %xmm11              # r = (S-u)/(S-qs)
        # k = 0 : star0 = rho*r
        movsd   (\P_B)(%rsp), %xmm1
        mulsd   %xmm11, %xmm1
        subsd   (\P_U)(%rsp), %xmm1         # - U0
        mulsd   %xmm8, %xmm1
        addsd   (\P_F)(%rsp), %xmm1
        movsd   %xmm1, 0(%rdi)
        # k = 1 : star1 = rho*r*qs
        movsd   (\P_B)(%rsp), %xmm1
        mulsd   %xmm11, %xmm1
        mulsd   %xmm9, %xmm1
        subsd   (\P_U+8)(%rsp), %xmm1       # - U1
        mulsd   %xmm8, %xmm1
        addsd   (\P_F+8)(%rsp), %xmm1
        movsd   %xmm1, 8(%rdi)
        # k = 2 : star2 = rho*v*r
        movsd   (\P_B)(%rsp), %xmm1
        mulsd   (\P_B+16)(%rsp), %xmm1
        mulsd   %xmm11, %xmm1
        subsd   (\P_U+16)(%rsp), %xmm1      # - U2
        mulsd   %xmm8, %xmm1
        addsd   (\P_F+16)(%rsp), %xmm1
        movsd   %xmm1, 16(%rdi)
        # k = 3 : star3 = rho*w*r
        movsd   (\P_B)(%rsp), %xmm1
        mulsd   (\P_B+24)(%rsp), %xmm1
        mulsd   %xmm11, %xmm1
        subsd   (\P_U+24)(%rsp), %xmm1      # - U3
        mulsd   %xmm8, %xmm1
        addsd   (\P_F+24)(%rsp), %xmm1
        movsd   %xmm1, 24(%rdi)
        # k = 4 : star4 = E*r + (ps*qs - p*u)/(S-qs)
        movsd   (\P_E)(%rsp), %xmm1
        mulsd   %xmm11, %xmm1               # E*r
        movsd   PS(%rsp), %xmm2
        mulsd   %xmm9, %xmm2                # ps*qs
        movsd   (\P_B+32)(%rsp), %xmm3
        mulsd   (\P_B+8)(%rsp), %xmm3       # p*u
        subsd   %xmm3, %xmm2
        divsd   %xmm10, %xmm2               # / (S-qs)
        addsd   %xmm2, %xmm1                # star4
        subsd   (\P_U+32)(%rsp), %xmm1      # - E
        mulsd   %xmm8, %xmm1
        addsd   (\P_F+32)(%rsp), %xmm1
        movsd   %xmm1, 32(%rdi)
        .endm

# ==================================================================
spark_riemann:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $FRAME, %rsp

        mov     %r8, HYB(%rsp)
        movsd   %xmm0, TINY(%rsp)
        movabsq $0x3FE0000000000000, %rax   # 0.5
        mov     %rax, HALF(%rsp)

        mov     %rdi, %r12                  # n
        mov     %rsi, %r13                  # qm
        mov     %rdx, %r14                  # qp
        mov     %rcx, %r15                  # shock
        mov     %r9,  %rbp                  # flux
        xor     %ebx, %ebx                  # f = 0

.Lloop:
        cmp     %r12, %rbx
        jg      .Ldone

        # rax = 7f
        mov     %rbx, %rax
        shl     $3, %rax
        sub     %rbx, %rax
        lea     (%r14,%rax,8), %r10         # &qp[7f]   : left state  (cell f-1 right face)
        lea     56(%r13,%rax,8), %r11       # &qm[7(f+1)]: right state (cell f left face)
        # rdi = flux + 40f
        lea     (%rbx,%rbx,4), %rax         # 5f
        lea     (%rbp,%rax,8), %rdi

        # copy states into frame
        xor     %ecx, %ecx
.Lcopy:
        movsd   (%r10,%rcx,8), %xmm0
        movsd   %xmm0, RL(%rsp,%rcx,8)
        movsd   (%r11,%rcx,8), %xmm0
        movsd   %xmm0, RR(%rsp,%rcx,8)
        inc     %rcx
        cmp     $7, %rcx
        jl      .Lcopy

        # zero-flux test
        xorpd   %xmm2, %xmm2
        movsd   TINY(%rsp), %xmm1
        CHKZ    RL
        CHKZ    RR
        CHKZ    (RL+32)
        CHKZ    (RR+32)

        # sound speeds and total energies
        SIDE    RL, CL, EL
        SIDE    RR, CR, ER

        # physical and conserved fluxes
        SIDEFLUX RL, EL, ULB, FLB
        SIDEFLUX RR, ER, URB, FRB

        # SL = min(uL - cL, uR - cR)
        movsd   (RL+8)(%rsp), %xmm0
        subsd   CL(%rsp), %xmm0
        movsd   (RR+8)(%rsp), %xmm1
        subsd   CR(%rsp), %xmm1
        minsd   %xmm1, %xmm0
        movsd   %xmm0, SLS(%rsp)

        # SR = max(uL + cL, uR + cR)
        movsd   (RL+8)(%rsp), %xmm0
        addsd   CL(%rsp), %xmm0
        movsd   (RR+8)(%rsp), %xmm1
        addsd   CR(%rsp), %xmm1
        maxsd   %xmm1, %xmm0
        movsd   %xmm0, SRS(%rsp)

        # hybrid and shock flag of cell f-1 (shock[f]) or cell f (shock[f+1])?
        cmpq    $0, HYB(%rsp)
        je      .Lhllc
        movq    (%r15,%rbx,8), %rax
        orq     8(%r15,%rbx,8), %rax
        je      .Lhllc

        # ---------------- HLLE ----------------
        movsd   SLS(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0                # SL > 0 ?
        ja      .Lretfl
        movsd   SRS(%rsp), %xmm0
        ucomisd %xmm0, %xmm1                # SR < 0 ?
        ja      .Lretfr

.Lhle:
        movsd   SRS(%rsp), %xmm0            # SR
        movsd   SLS(%rsp), %xmm1            # SL
        movsd   %xmm0, %xmm6
        mulsd   %xmm1, %xmm6                # SR*SL
        movsd   %xmm0, %xmm7
        subsd   %xmm1, %xmm7                # SR - SL
        xor     %ecx, %ecx
.Lhle_l:
        movsd   FLB(%rsp,%rcx,8), %xmm2
        mulsd   %xmm0, %xmm2                # SR*FL
        movsd   FRB(%rsp,%rcx,8), %xmm3
        mulsd   %xmm1, %xmm3                # SL*FR
        subsd   %xmm3, %xmm2
        movsd   URB(%rsp,%rcx,8), %xmm3
        subsd   ULB(%rsp,%rcx,8), %xmm3     # UR - UL
        mulsd   %xmm6, %xmm3                # SR*SL*(UR-UL)
        addsd   %xmm3, %xmm2
        divsd   %xmm7, %xmm2
        movsd   %xmm2, (%rdi,%rcx,8)
        inc     %rcx
        cmp     $5, %rcx
        jl      .Lhle_l
        jmp     .Lnext

        # ---------------- HLLC ----------------
.Lhllc:
        movsd   SLS(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0                # SL >= 0 ?
        jae     .Lretfl

        # contact speed qs and contact pressure ps
        movsd   SRS(%rsp), %xmm0
        subsd   (RR+8)(%rsp), %xmm0         # a = SR - uR
        movsd   SLS(%rsp), %xmm1
        subsd   (RL+8)(%rsp), %xmm1         # b = SL - uL
        movsd   (RR)(%rsp), %xmm2
        mulsd   %xmm0, %xmm2                # rR*a
        movsd   (RL)(%rsp), %xmm3
        mulsd   %xmm1, %xmm3                # rL*b
        movsd   %xmm2, %xmm4
        subsd   %xmm3, %xmm4                # D = rR*a - rL*b
        movsd   %xmm2, %xmm5
        mulsd   (RR+8)(%rsp), %xmm5         # rR*a*uR
        movsd   %xmm3, %xmm6
        mulsd   (RL+8)(%rsp), %xmm6         # rL*b*uL
        subsd   %xmm6, %xmm5
        addsd   (RL+32)(%rsp), %xmm5        # + pL
        subsd   (RR+32)(%rsp), %xmm5        # - pR
        divsd   %xmm4, %xmm5                # qs
        movsd   %xmm5, QS(%rsp)
        movsd   %xmm5, %xmm7
        subsd   (RL+8)(%rsp), %xmm7         # qs - uL
        mulsd   %xmm3, %xmm7                # rL*b*(qs-uL)
        addsd   (RL+32)(%rsp), %xmm7        # + pL
        movsd   %xmm7, PS(%rsp)

        xorpd   %xmm1, %xmm1
        movsd   QS(%rsp), %xmm0
        ucomisd %xmm1, %xmm0                # qs >= 0 ?
        jae     .Lleft
        movsd   SRS(%rsp), %xmm0
        ucomisd %xmm1, %xmm0                # SR >= 0 ?
        jae     .Lright
        jmp     .Lretfr

.Lleft:
        HLLC_SIDE RL, EL, ULB, FLB, SLS
        jmp     .Lnext

.Lright:
        HLLC_SIDE RR, ER, URB, FRB, SRS
        jmp     .Lnext

        # ---------------- helpers ----------------
.Lretfl:
        lea     FLB(%rsp), %rsi
        jmp     .Lcopy5
.Lretfr:
        lea     FRB(%rsp), %rsi
.Lcopy5:
        xor     %ecx, %ecx
.Lc5:
        movsd   (%rsi,%rcx,8), %xmm0
        movsd   %xmm0, (%rdi,%rcx,8)
        inc     %rcx
        cmp     $5, %rcx
        jl      .Lc5
        jmp     .Lnext

.Lzero:
        xorpd   %xmm0, %xmm0
        xor     %ecx, %ecx
.Lz5:
        movsd   %xmm0, (%rdi,%rcx,8)
        inc     %rcx
        cmp     $5, %rcx
        jl      .Lz5
        # fall through

.Lnext:
        inc     %rbx
        jmp     .Lloop

.Ldone:
        add     $FRAME, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   spark_riemann, .-spark_riemann

        .section .note.GNU-stack,"",@progbits
