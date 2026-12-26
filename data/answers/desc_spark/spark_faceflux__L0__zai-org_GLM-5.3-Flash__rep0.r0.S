# spark_faceflux - x86-64 GNU as, AT&T syntax, AVX scalar implementation
# void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
#                     double tiny, double smalldens, double smallpres,
#                     double cvisc, double *flux);
# args: n=%rdi q=%rsi shock=%rdx hybrid=%rcx tiny=%xmm0 smalldens=%xmm1
#       smallpres=%xmm2 cvisc=%xmm3 flux=%r8

    .text
    .globl spark_faceflux
    .type  spark_faceflux, @function
    .p2align 4
spark_faceflux:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $648, %rsp

    # ---- save arguments ----
    mov    %rdi, %r14                  # n
    mov    %rsi, %r15                  # q
    mov    %rdx, %r13                  # shock
    mov    %r8,  %r12                  # flux
    mov    %rcx, 408(%rsp)             # hybrid
    vmovsd %xmm0, 416(%rsp)            # tiny
    vmovsd %xmm1, 424(%rsp)            # smalldens
    vmovsd %xmm2, 432(%rsp)            # smallpres
    vmovsd %xmm3, 440(%rsp)            # cvisc

    # ---- derived constants (stack scratch) ----
    vmovsd C6(%rip), %xmm1
    vmovsd C2(%rip), %xmm0
    vdivsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, 464(%rsp)            # 2/6
    vmovsd C7(%rip), %xmm0
    vdivsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, 472(%rsp)            # 7/6
    vmovsd C11(%rip), %xmm0
    vdivsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, 480(%rsp)            # 11/6
    vmovsd C1(%rip), %xmm0
    vdivsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, 488(%rsp)            # 1/6
    vmovsd C5(%rip), %xmm0
    vdivsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, 496(%rsp)            # 5/6
    vmovsd C12(%rip), %xmm1
    vmovsd C13(%rip), %xmm0
    vdivsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, 456(%rsp)            # 13/12

    mov    $-1, %rbx                   # c = -1

.Lloop:
    # ================= flattening(q, c) =================
    lea    3(%rbx), %rax
    imul   $56, %rax, %rax
    add    %r15, %rax                  # &Q(c-1,0)
    vmovsd C1(%rip), %xmm9             # m = 1.0
    mov    $3, %ecx
.Lflat:
    vmovsd 88(%rax), %xmm0             # P(ii+1)
    vsubsd -24(%rax), %xmm0, %xmm0     # - P(ii-1) -> dp
    vandpd ABSM(%rip), %xmm0, %xmm0    # ad
    vmovsd 144(%rax), %xmm1            # P(ii+2)
    vsubsd -88(%rax), %xmm1, %xmm1     # - P(ii-2) -> dp2
    vandpd ABSM(%rip), %xmm1, %xmm1    # ad2
    vmovsd C1E99(%rip), %xmm2
    vmaxsd %xmm1, %xmm2, %xmm2         # max(ad2,1e-99)
    vdivsd %xmm2, %xmm0, %xmm3         # beta
    vmovsd 40(%rax), %xmm4             # GAMC(ii)
    vmulsd 32(%rax), %xmm4, %xmm4      # GAMC*P
    vdivsd %xmm4, %xmm0, %xmm5         # z
    vmovsd C085(%rip), %xmm6
    vsubsd %xmm3, %xmm6, %xmm6         # 0.85 - beta
    vmovsd C085(%rip), %xmm7
    vsubsd C075(%rip), %xmm7, %xmm7    # 0.85 - 0.75
    vdivsd %xmm7, %xmm6, %xmm6         # f
    vminsd C1(%rip), %xmm6, %xmm6      # f = min(f,1)
    vmaxsd C0(%rip), %xmm6, %xmm6      # f = max(f,0)
    vmovsd 64(%rax), %xmm4             # VELX(ii+1)
    vcomisd -48(%rax), %xmm4           # VELX(ii+1) < VELX(ii-1) ?
    jnb    .Lflat_else
    vmovsd C075(%rip), %xmm7
    vsubsd %xmm5, %xmm7, %xmm7         # 0.75 - z
    vdivsd Cp5(%rip), %xmm7, %xmm7     # /(0.75-0.25)
    vminsd C1(%rip), %xmm7, %xmm7
    vmaxsd C0(%rip), %xmm7, %xmm7
    vmaxsd %xmm7, %xmm6, %xmm6         # f = max(f, fz)
    jmp    .Lflat_min
.Lflat_else:
    vmovsd C1(%rip), %xmm6             # f = 1.0
.Lflat_min:
    vminsd %xmm6, %xmm9, %xmm9         # m = min(m, f)
    add    $56, %rax
    dec    %ecx
    jnz    .Lflat
    vmovsd %xmm9, 448(%rsp)            # store flattening factor

    # base pointer of cell c
    lea    4(%rbx), %rax
    imul   $56, %rax, %rax
    add    %r15, %rax
    mov    %rax, %rbp                  # rbp = &Q(c,0)

    # ================= reconstruct(q, c, f) =================
    # stack: qm at 0(%rsp), qp at 56(%rsp)
    mov    %rbp, %rax
    mov    %rsp, %rsi                  # rsi = &qm[v]
    lea    56(%rsp), %r9               # r9  = &qp[v]
    mov    $7, %edx
    vmovsd 448(%rsp), %xmm12           # f
    vmovsd C1(%rip), %xmm13
    vsubsd %xmm12, %xmm13, %xmm13      # 1 - f
.Lrec:
    vmovsd -112(%rax), %xmm0           # s0
    vmovsd -56(%rax), %xmm1           # s1
    vmovsd (%rax), %xmm2               # s2
    vmovsd 56(%rax), %xmm3             # s3
    vmovsd 112(%rax), %xmm4            # s4
    # b1
    vmulsd C2(%rip), %xmm1, %xmm5
    vsubsd %xmm5, %xmm0, %xmm5
    vaddsd %xmm2, %xmm5, %xmm5         # t
    vmulsd C4(%rip), %xmm1, %xmm6
    vsubsd %xmm6, %xmm0, %xmm6
    vmulsd C3(%rip), %xmm2, %xmm8
    vaddsd %xmm8, %xmm6, %xmm6         # u
    vmulsd %xmm5, %xmm5, %xmm7
    vmulsd 456(%rsp), %xmm7, %xmm7     # 13/12 * t*t
    vmulsd %xmm6, %xmm6, %xmm8
    vmulsd C025(%rip), %xmm8, %xmm8    # 0.25 * u*u
    vaddsd %xmm8, %xmm7, %xmm7         # b1
    # b2
    vmulsd C2(%rip), %xmm2, %xmm5
    vsubsd %xmm5, %xmm1, %xmm5
    vaddsd %xmm3, %xmm5, %xmm5         # t
    vsubsd %xmm3, %xmm1, %xmm6         # u
    vmulsd %xmm5, %xmm5, %xmm9
    vmulsd 456(%rsp), %xmm9, %xmm9
    vmulsd %xmm6, %xmm6, %xmm8
    vmulsd C025(%rip), %xmm8, %xmm8
    vaddsd %xmm8, %xmm9, %xmm9         # b2
    # b3
    vmulsd C2(%rip), %xmm3, %xmm5
    vsubsd %xmm5, %xmm2, %xmm5
    vaddsd %xmm4, %xmm5, %xmm5         # t
    vmulsd C3(%rip), %xmm2, %xmm6
    vmulsd C4(%rip), %xmm3, %xmm8
    vsubsd %xmm8, %xmm6, %xmm6
    vaddsd %xmm4, %xmm6, %xmm6         # u
    vmulsd %xmm5, %xmm5, %xmm10
    vmulsd 456(%rsp), %xmm10, %xmm10
    vmulsd %xmm6, %xmm6, %xmm8
    vmulsd C025(%rip), %xmm8, %xmm8
    vaddsd %xmm8, %xmm10, %xmm10       # b3
    # tau and corrected betas
    vsubsd %xmm10, %xmm7, %xmm11
    vandpd ABSM(%rip), %xmm11, %xmm11 # tau = |b1-b3|
    vaddsd C1E36(%rip), %xmm7, %xmm14
    vdivsd %xmm14, %xmm11, %xmm14
    vaddsd C1(%rip), %xmm14, %xmm7     # b1
    vaddsd C1E36(%rip), %xmm9, %xmm14
    vdivsd %xmm14, %xmm11, %xmm14
    vaddsd C1(%rip), %xmm14, %xmm9     # b2
    vaddsd C1E36(%rip), %xmm10, %xmm14
    vdivsd %xmm14, %xmm11, %xmm14
    vaddsd C1(%rip), %xmm14, %xmm10    # b3
    # ---- WENO up ----
    vmulsd C01(%rip), %xmm7, %xmm11    # a1 = 0.1*b1
    vmulsd C06(%rip), %xmm9, %xmm5     # a2 = 0.6*b2
    vmulsd C03(%rip), %xmm10, %xmm6    # a3 = 0.3*b3
    vaddsd %xmm5, %xmm11, %xmm8
    vaddsd %xmm6, %xmm8, %xmm8
    vmovsd C1(%rip), %xmm14
    vdivsd %xmm8, %xmm14, %xmm8        # inv = 1/sum
    vmulsd %xmm8, %xmm11, %xmm11       # inv*a1
    vmulsd %xmm8, %xmm5, %xmm5         # inv*a2
    vmulsd %xmm8, %xmm6, %xmm6         # inv*a3
    vmulsd 464(%rsp), %xmm0, %xmm15    # (2/6)s0
    vmulsd 472(%rsp), %xmm1, %xmm8     # (7/6)s1
    vxorpd SIGNM(%rip), %xmm8, %xmm8   # negate -> (-7/6)s1
    vaddsd %xmm8, %xmm15, %xmm15
    vmulsd 480(%rsp), %xmm2, %xmm8     # (11/6)s2
    vaddsd %xmm8, %xmm15, %xmm15
    vmulsd %xmm11, %xmm15, %xmm15      # (inv*a1)*C
    vmulsd 488(%rsp), %xmm1, %xmm14    # (1/6)s1
    vxorpd SIGNM(%rip), %xmm14, %xmm14
    vmulsd 496(%rsp), %xmm2, %xmm8     # (5/6)s2
    vaddsd %xmm8, %xmm14, %xmm14
    vmulsd 464(%rsp), %xmm3, %xmm8     # (2/6)s3
    vaddsd %xmm8, %xmm14, %xmm14
    vmulsd %xmm5, %xmm14, %xmm14       # (inv*a2)*A
    vaddsd %xmm14, %xmm15, %xmm15
    vmulsd 464(%rsp), %xmm2, %xmm14    # (2/6)s2
    vmulsd 496(%rsp), %xmm3, %xmm8     # (5/6)s3
    vaddsd %xmm8, %xmm14, %xmm14
    vmulsd 488(%rsp), %xmm4, %xmm8     # (1/6)s4
    vxorpd SIGNM(%rip), %xmm8, %xmm8
    vaddsd %xmm8, %xmm14, %xmm14
    vmulsd %xmm6, %xmm14, %xmm14       # (inv*a3)*B
    vaddsd %xmm14, %xmm15, %xmm15      # up
    vmulsd %xmm12, %xmm15, %xmm15      # f*up
    vmulsd %xmm2, %xmm13, %xmm14       # (1-f)*s2
    vaddsd %xmm14, %xmm15, %xmm15
    vmovapd %xmm15, %xmm11             # keep up in xmm11
    # ---- WENO down ----
    vmulsd C03(%rip), %xmm7, %xmm14    # a1 = 0.3*b1
    vmulsd C06(%rip), %xmm9, %xmm5     # a2 = 0.6*b2
    vmulsd C01(%rip), %xmm10, %xmm6    # a3 = 0.1*b3
    vaddsd %xmm5, %xmm14, %xmm8
    vaddsd %xmm6, %xmm8, %xmm8
    vmovsd C1(%rip), %xmm15
    vdivsd %xmm8, %xmm15, %xmm8        # inv
    vmulsd %xmm8, %xmm14, %xmm14       # inv*a1
    vmulsd %xmm8, %xmm5, %xmm5         # inv*a2
    vmulsd %xmm8, %xmm6, %xmm6         # inv*a3
    vmulsd 488(%rsp), %xmm0, %xmm15    # (1/6)s0
    vxorpd SIGNM(%rip), %xmm15, %xmm15 # (-1/6)s0
    vmulsd 496(%rsp), %xmm1, %xmm8     # (5/6)s1
    vaddsd %xmm8, %xmm15, %xmm15
    vmulsd 464(%rsp), %xmm2, %xmm8     # (2/6)s2
    vaddsd %xmm8, %xmm15, %xmm15
    vmulsd %xmm14, %xmm15, %xmm15      # (inv*a1)*C
    vmulsd 464(%rsp), %xmm1, %xmm8     # (2/6)s1
    vmulsd 496(%rsp), %xmm2, %xmm14    # (5/6)s2
    vaddsd %xmm14, %xmm8, %xmm8
    vmulsd 488(%rsp), %xmm3, %xmm14    # (1/6)s3
    vxorpd SIGNM(%rip), %xmm14, %xmm14
    vaddsd %xmm14, %xmm8, %xmm8
    vmulsd %xmm5, %xmm8, %xmm8         # (inv*a2)*A
    vaddsd %xmm8, %xmm15, %xmm15
    vmulsd 480(%rsp), %xmm2, %xmm8     # (11/6)s2
    vmulsd 472(%rsp), %xmm3, %xmm14    # (7/6)s3
    vxorpd SIGNM(%rip), %xmm14, %xmm14 # (-7/6)s3
    vaddsd %xmm14, %xmm8, %xmm8
    vmulsd 464(%rsp), %xmm4, %xmm14    # (2/6)s4
    vaddsd %xmm14, %xmm8, %xmm8
    vmulsd %xmm6, %xmm8, %xmm8         # (inv*a3)*B
    vaddsd %xmm8, %xmm15, %xmm15       # um
    vmulsd %xmm12, %xmm15, %xmm15      # f*um
    vmulsd %xmm2, %xmm13, %xmm8        # (1-f)*s2
    vaddsd %xmm8, %xmm15, %xmm15
    # monotonicity limiter
    vsubsd %xmm2, %xmm11, %xmm14       # up - s2
    vsubsd %xmm15, %xmm2, %xmm8        # s2 - um
    vmulsd %xmm8, %xmm14, %xmm14
    vcomisd C0(%rip), %xmm14
    jbe    .Lrec_mono
    jmp    .Lrec_store
.Lrec_mono:
    vmovapd %xmm2, %xmm11              # up = s2
    vmovapd %xmm2, %xmm15              # um = s2
.Lrec_store:
    vmovsd %xmm15, (%rsi)              # qm[v] = um
    vmovsd %xmm11, (%r9)               # qp[v] = up
    add    $8, %rax
    add    $8, %rsi
    add    $8, %r9
    dec    %edx
    jnz    .Lrec

    # floors
    vmovsd 56(%rsp), %xmm0
    vcomisd 424(%rsp), %xmm0
    jnb    .Lfl1
    vmovsd 424(%rsp), %xmm0
    vmovsd %xmm0, 56(%rsp)
.Lfl1:
    vmovsd 88(%rsp), %xmm0
    vcomisd 432(%rsp), %xmm0
    jnb    .Lfl2
    vmovsd 432(%rsp), %xmm0
    vmovsd %xmm0, 88(%rsp)
.Lfl2:
    vmovsd (%rsp), %xmm0
    vcomisd 424(%rsp), %xmm0
    jnb    .Lfl3
    vmovsd 424(%rsp), %xmm0
    vmovsd %xmm0, (%rsp)
.Lfl3:
    vmovsd 32(%rsp), %xmm0
    vcomisd 432(%rsp), %xmm0
    jnb    .Lfl4
    vmovsd 432(%rsp), %xmm0
    vmovsd %xmm0, 32(%rsp)
.Lfl4:

    # ================= face work (c >= 0) =================
    test   %rbx, %rbx
    js     .Lskip
    imul   $40, %rbx, %rax
    add    %r12, %rax
    mov    %rax, %rdi                  # rdi = flux + 5*c
    xor    %r10d, %r10d                # hll flag
    # hll = hybrid && (shock[c] || shock[c+1])
    cmpq   $0, 408(%rsp)
    je     .Lnoflag
    mov    (%r13,%rbx,8), %rax
    test   %rax, %rax
    jnz    .Lsetflag
    mov    8(%r13,%rbx,8), %rax
    test   %rax, %rax
    jz     .Lnoflag
.Lsetflag:
    mov    $1, %r10d
.Lnoflag:
    # ---------------- riemann(prevp, qm, hll, tiny, F) ----------------
    vmovsd 112(%rsp), %xmm0            # rL
    vmovsd 120(%rsp), %xmm1            # uL
    vmovsd 144(%rsp), %xmm2            # pL
    vmovsd (%rsp), %xmm3               # rR
    vmovsd 8(%rsp), %xmm4              # uR
    vmovsd 32(%rsp), %xmm5             # pR
    vmovsd 416(%rsp), %xmm6            # tiny
    vcomisd %xmm6, %xmm0
    jae    .Lk2
    vcomisd C0(%rip), %xmm0
    ja     .Lzflux
.Lk2:
    vcomisd %xmm6, %xmm3
    jae    .Lk3
    vcomisd C0(%rip), %xmm3
    ja     .Lzflux
.Lk3:
    vcomisd %xmm6, %xmm2
    jae    .Lk4
    vcomisd C0(%rip), %xmm2
    ja     .Lzflux
.Lk4:
    vcomisd %xmm6, %xmm5
    jae    .Lk5
    vcomisd C0(%rip), %xmm5
    ja     .Lzflux
.Lk5:
    # cL = sqrt(GAMC*L * pL / rL)
    vmovsd 152(%rsp), %xmm7
    vmulsd %xmm2, %xmm7, %xmm7
    vdivsd %xmm0, %xmm7, %xmm7
    vsqrtsd %xmm7, %xmm7, %xmm7
    vsubsd %xmm7, %xmm1, %xmm8         # uL - cL
    vaddsd %xmm7, %xmm1, %xmm9         # uL + cL
    # cR = sqrt(GAMC*R * pR / rR)
    vmovsd 40(%rsp), %xmm10
    vmulsd %xmm5, %xmm10, %xmm10
    vdivsd %xmm3, %xmm10, %xmm10
    vsqrtsd %xmm10, %xmm10, %xmm10
    vsubsd %xmm10, %xmm4, %xmm11       # uR - cR
    vaddsd %xmm10, %xmm4, %xmm12       # uR + cR
    vminsd %xmm11, %xmm8, %xmm13       # SL = min(uL-cL, uR-cR)
    vmaxsd %xmm12, %xmm9, %xmm14       # SR = max(uL+cL, uR+cR)
    vmovsd %xmm13, 520(%rsp)
    vmovsd %xmm14, 528(%rsp)

    # u2L, UL[]
    vmulsd %xmm1, %xmm1, %xmm8
    vmovsd 128(%rsp), %xmm9
    vmulsd %xmm9, %xmm9, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8
    vmovsd 136(%rsp), %xmm9
    vmulsd %xmm9, %xmm9, %xmm9
    vaddsd %xmm9, %xmm8, %xmm8         # u2L
    vmovsd %xmm0, 168(%rsp)            # UL[0]
    vmulsd %xmm1, %xmm0, %xmm9
    vmovsd %xmm9, 176(%rsp)            # UL[1]
    vmovsd 128(%rsp), %xmm9
    vmulsd %xmm0, %xmm9, %xmm9
    vmovsd %xmm9, 184(%rsp)            # UL[2]
    vmovsd 136(%rsp), %xmm9
    vmulsd %xmm0, %xmm9, %xmm9
    vmovsd %xmm9, 192(%rsp)            # UL[3]
    vmulsd Cp5(%rip), %xmm0, %xmm9     # 0.5*rL
    vmulsd %xmm8, %xmm9, %xmm9
    vaddsd 160(%rsp), %xmm9, %xmm9
    vmovsd %xmm9, 200(%rsp)            # UL[4]
    # u2R, UR[]
    vmulsd %xmm4, %xmm4, %xmm11
    vmovsd 16(%rsp), %xmm12
    vmulsd %xmm12, %xmm12, %xmm12
    vaddsd %xmm12, %xmm11, %xmm11
    vmovsd 24(%rsp), %xmm12
    vmulsd %xmm12, %xmm12, %xmm12
    vaddsd %xmm12, %xmm11, %xmm11      # u2R
    vmovsd %xmm3, 208(%rsp)            # UR[0]
    vmulsd %xmm4, %xmm3, %xmm12
    vmovsd %xmm12, 216(%rsp)           # UR[1]
    vmovsd 16(%rsp), %xmm12
    vmulsd %xmm3, %xmm12, %xmm12
    vmovsd %xmm12, 224(%rsp)           # UR[2]
    vmovsd 24(%rsp), %xmm12
    vmulsd %xmm3, %xmm12, %xmm12
    vmovsd %xmm12, 232(%rsp)           # UR[3]
    vmulsd Cp5(%rip), %xmm3, %xmm12
    vmulsd %xmm11, %xmm12, %xmm12
    vaddsd 48(%rsp), %xmm12, %xmm12
    vmovsd %xmm12, 240(%rsp)           # UR[4]
    # FL[]
    vmulsd %xmm1, %xmm0, %xmm15        # FL[0] = rL*uL
    vmovsd %xmm15, 248(%rsp)
    vmulsd %xmm1, %xmm15, %xmm14
    vaddsd %xmm2, %xmm14, %xmm14
    vmovsd %xmm14, 256(%rsp)           # FL[1]
    vmovsd 128(%rsp), %xmm14
    vmulsd %xmm15, %xmm14, %xmm14
    vmovsd %xmm14, 264(%rsp)           # FL[2]
    vmovsd 136(%rsp), %xmm14
    vmulsd %xmm15, %xmm14, %xmm14
    vmovsd %xmm14, 272(%rsp)           # FL[3]
    vmovsd 200(%rsp), %xmm14
    vaddsd %xmm2, %xmm14, %xmm14
    vmulsd %xmm1, %xmm14, %xmm14
    vmovsd %xmm14, 280(%rsp)           # FL[4]
    # FR[]
    vmulsd %xmm4, %xmm3, %xmm15        # FR[0] = rR*uR
    vmovsd %xmm15, 288(%rsp)
    vmulsd %xmm4, %xmm15, %xmm14
    vaddsd %xmm5, %xmm14, %xmm14
    vmovsd %xmm14, 296(%rsp)           # FR[1]
    vmovsd 16(%rsp), %xmm14
    vmulsd %xmm15, %xmm14, %xmm14
    vmovsd %xmm14, 304(%rsp)           # FR[2]
    vmovsd 24(%rsp), %xmm14
    vmulsd %xmm15, %xmm14, %xmm14
    vmovsd %xmm14, 312(%rsp)           # FR[3]
    vmovsd 240(%rsp), %xmm14
    vaddsd %xmm5, %xmm14, %xmm14
    vmulsd %xmm4, %xmm14, %xmm14
    vmovsd %xmm14, 320(%rsp)           # FR[4]

    test   %r10d, %r10d
    jnz    .Lhllp

    # -------- HLLC (non-hybrid) path --------
    vmovsd 520(%rsp), %xmm0            # SL
    vcomisd C0(%rip), %xmm0
    jae    .LcpFL                      # SL >= 0 -> FL
    vmovsd 528(%rsp), %xmm1            # SR
    vmovsd 112(%rsp), %xmm2            # rL
    vmovsd 120(%rsp), %xmm3            # uL
    vmovsd (%rsp), %xmm4               # rR
    vmovsd 8(%rsp), %xmm5              # uR
    # qs numerator / denominator
    vmulsd %xmm5, %xmm4, %xmm6         # rR*uR
    vsubsd %xmm5, %xmm1, %xmm7         # SR-uR
    vmulsd %xmm7, %xmm6, %xmm6         # rR*uR*(SR-uR)
    vmulsd %xmm4, %xmm7, %xmm7         # rR*(SR-uR)  (D2)
    vmulsd %xmm3, %xmm2, %xmm8         # rL*uL
    vsubsd %xmm3, %xmm0, %xmm9         # SL-uL
    vmulsd %xmm9, %xmm8, %xmm8         # rL*uL*(SL-uL)
    vmulsd %xmm2, %xmm9, %xmm9         # rL*(SL-uL)  (D1)
    vsubsd %xmm8, %xmm6, %xmm6
    vmovsd 144(%rsp), %xmm10           # pL
    vaddsd %xmm10, %xmm6, %xmm6
    vsubsd 32(%rsp), %xmm6, %xmm6      # + pL - pR
    vsubsd %xmm9, %xmm7, %xmm7         # D2 - D1
    vdivsd %xmm7, %xmm6, %xmm6         # qs
    vmovsd %xmm6, 552(%rsp)
    # nL, dL, nR, dR, ps
    vsubsd %xmm3, %xmm0, %xmm8         # nL = SL-uL
    vmovsd %xmm8, 568(%rsp)
    vmulsd %xmm8, %xmm2, %xmm12        # rL*nL
    vsubsd %xmm3, %xmm6, %xmm13        # qs-uL
    vmulsd %xmm13, %xmm12, %xmm12
    vaddsd %xmm10, %xmm12, %xmm12      # ps
    vmovsd %xmm12, 560(%rsp)
    vsubsd %xmm6, %xmm0, %xmm9         # dL = SL-qs
    vmovsd %xmm9, 576(%rsp)
    vsubsd %xmm5, %xmm1, %xmm8         # nR = SR-uR
    vmovsd %xmm8, 584(%rsp)
    vsubsd %xmm6, %xmm1, %xmm9         # dR = SR-qs
    vmovsd %xmm9, 592(%rsp)
    vcomisd C0(%rip), %xmm6
    jae    .LcaseL                     # qs >= 0
    vcomisd C0(%rip), %xmm1
    jae    .LcaseR                     # SR >= 0
    jmp    .LcpFR                      # else FR

.LcaseL:
    vmovsd 520(%rsp), %xmm7            # S = SL
    vmovsd %xmm7, 600(%rsp)
    movq   $168, 608(%rsp)             # U = UL
    movq   $248, 616(%rsp)             # FF = FL
    vmovsd 568(%rsp), %xmm8            # nL
    vmovsd 576(%rsp), %xmm9            # dL
    vmovsd 552(%rsp), %xmm12           # qs
    vmovsd 168(%rsp), %xmm11           # UL[0]
    vmulsd %xmm8, %xmm11, %xmm11
    vdivsd %xmm9, %xmm11, %xmm11
    vmovsd %xmm11, 328(%rsp)           # US[0]
    vmulsd %xmm12, %xmm11, %xmm11
    vmovsd %xmm11, 336(%rsp)           # US[1]
    vmovsd 184(%rsp), %xmm11           # UL[2]
    vmulsd %xmm8, %xmm11, %xmm11
    vdivsd %xmm9, %xmm11, %xmm11
    vmovsd %xmm11, 344(%rsp)           # US[2]
    vmovsd 192(%rsp), %xmm11           # UL[3]
    vmulsd %xmm8, %xmm11, %xmm11
    vdivsd %xmm9, %xmm11, %xmm11
    vmovsd %xmm11, 352(%rsp)           # US[3]
    vmovsd 200(%rsp), %xmm11           # UL[4]
    vmulsd %xmm8, %xmm11, %xmm11
    vdivsd %xmm9, %xmm11, %xmm11
    vmovsd 560(%rsp), %xmm13           # ps
    vmulsd %xmm12, %xmm13, %xmm13      # ps*qs
    vmovsd 144(%rsp), %xmm14           # pL
    vmulsd 120(%rsp), %xmm14, %xmm14   # pL*uL
    vsubsd %xmm14, %xmm13, %xmm13
    vdivsd %xmm9, %xmm13, %xmm13
    vaddsd %xmm13, %xmm11, %xmm11
    vmovsd %xmm11, 360(%rsp)           # US[4]
    jmp    .Lfin

.LcaseR:
    vmovsd 528(%rsp), %xmm7            # S = SR
    vmovsd %xmm7, 600(%rsp)
    movq   $208, 608(%rsp)             # U = UR
    movq   $288, 616(%rsp)             # FF = FR
    vmovsd 584(%rsp), %xmm8            # nR
    vmovsd 592(%rsp), %xmm9            # dR
    vmovsd 552(%rsp), %xmm12           # qs
    vmovsd 208(%rsp), %xmm11           # UR[0]
    vmulsd %xmm8, %xmm11, %xmm11
    vdivsd %xmm9, %xmm11, %xmm11
    vmovsd %xmm11, 328(%rsp)           # US[0]
    vmulsd %xmm12, %xmm11, %xmm11
    vmovsd %xmm11, 336(%rsp)           # US[1]
    vmovsd 224(%rsp), %xmm11           # UR[2]
    vmulsd %xmm8, %xmm11, %xmm11
    vdivsd %xmm9, %xmm11, %xmm11
    vmovsd %xmm11, 344(%rsp)           # US[2]
    vmovsd 232(%rsp), %xmm11           # UR[3]
    vmulsd %xmm8, %xmm11, %xmm11
    vdivsd %xmm9, %xmm11, %xmm11
    vmovsd %xmm11, 352(%rsp)           # US[3]
    vmovsd 240(%rsp), %xmm11           # UR[4]
    vmulsd %xmm8, %xmm11, %xmm11
    vdivsd %xmm9, %xmm11, %xmm11
    vmovsd 560(%rsp), %xmm13           # ps
    vmulsd %xmm12, %xmm13, %xmm13      # ps*qs
    vmovsd 32(%rsp), %xmm14            # pR
    vmulsd 8(%rsp), %xmm14, %xmm14     # pR*uR
    vsubsd %xmm14, %xmm13, %xmm13
    vdivsd %xmm9, %xmm13, %xmm13
    vaddsd %xmm13, %xmm11, %xmm11
    vmovsd %xmm11, 360(%rsp)           # US[4]
    jmp    .Lfin

.Lfin:
    mov    616(%rsp), %rsi             # FF
    mov    608(%rsp), %rdx             # U
    vmovsd 600(%rsp), %xmm15           # S
    xor    %ecx, %ecx
.Lfin1:
    vmovsd (%rdx,%rcx,8), %xmm0        # U[v]
    vmovsd 328(%rsp,%rcx,8), %xmm1     # US[v]
    vsubsd %xmm0, %xmm1, %xmm1
    vmulsd %xmm15, %xmm1, %xmm1        # S*(US-U)
    vmovsd (%rsi,%rcx,8), %xmm0        # FF[v]
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%rcx,8)        # F[v]
    inc    %rcx
    cmp    $5, %rcx
    jb     .Lfin1
    jmp    .Lvisc

.LcpFL:
    xor    %ecx, %ecx
.LcpFL1:
    vmovsd 248(%rsp,%rcx,8), %xmm4
    vmovsd %xmm4, (%rdi,%rcx,8)
    inc    %rcx
    cmp    $5, %rcx
    jb     .LcpFL1
    jmp    .Lvisc

.LcpFR:
    xor    %ecx, %ecx
.LcpFR1:
    vmovsd 288(%rsp,%rcx,8), %xmm4
    vmovsd %xmm4, (%rdi,%rcx,8)
    inc    %rcx
    cmp    $5, %rcx
    jb     .LcpFR1
    jmp    .Lvisc

    # -------- HLL (hybrid) path --------
.Lhllp:
    vmovsd 520(%rsp), %xmm0            # SL
    vcomisd C0(%rip), %xmm0
    ja     .LcpFL                      # SL > 0 -> FL
    vmovsd 528(%rsp), %xmm1            # SR
    vcomisd C0(%rip), %xmm1
    jb     .LcpFR                      # SR < 0 -> FR
    vmulsd %xmm1, %xmm0, %xmm2         # SR*SL
    vsubsd %xmm0, %xmm1, %xmm3         # SR - SL
    xor    %ecx, %ecx
.Lhl1:
    vmovsd 248(%rsp,%rcx,8), %xmm4     # FL[v]
    vmulsd %xmm1, %xmm4, %xmm4         # SR*FL
    vmovsd 288(%rsp,%rcx,8), %xmm5     # FR[v]
    vmulsd %xmm0, %xmm5, %xmm5         # SL*FR
    vsubsd %xmm5, %xmm4, %xmm4
    vmovsd 208(%rsp,%rcx,8), %xmm5     # UR[v]
    vsubsd 168(%rsp,%rcx,8), %xmm5, %xmm5  # UR-UL
    vmulsd %xmm2, %xmm5, %xmm5         # *SR*SL
    vaddsd %xmm5, %xmm4, %xmm4
    vdivsd %xmm3, %xmm4, %xmm4         # /(SR-SL)
    vmovsd %xmm4, (%rdi,%rcx,8)
    inc    %rcx
    cmp    $5, %rcx
    jb     .Lhl1
    jmp    .Lvisc

.Lzflux:
    vxorpd %xmm4, %xmm4, %xmm4
    vmovsd %xmm4, (%rdi)
    vmovsd %xmm4, 8(%rdi)
    vmovsd %xmm4, 16(%rdi)
    vmovsd %xmm4, 24(%rdi)
    vmovsd %xmm4, 32(%rdi)
    jmp    .Lvisc

    # ---------------- artificial viscosity ----------------
.Lvisc:
    # d = -(b.v - a.v) = a.vx - b.vx
    vmovsd -48(%rbp), %xmm0            # a.vx
    vsubsd 8(%rbp), %xmm0, %xmm0       # d
    vmaxsd C0(%rip), %xmm0, %xmm0      # max(d,0)
    vmulsd 440(%rsp), %xmm0, %xmm0     # avisc = cvisc * max(d,0)
    # ea = aD*0.5*u2a + aRhoe
    vmovsd -56(%rbp), %xmm1            # aD
    vmulsd Cp5(%rip), %xmm1, %xmm1     # aD*0.5
    vmovsd -48(%rbp), %xmm2
    vmulsd %xmm2, %xmm2, %xmm2
    vmovsd -40(%rbp), %xmm3
    vmulsd %xmm3, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd -32(%rbp), %xmm3
    vmulsd %xmm3, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2         # u2a
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd -8(%rbp), %xmm1, %xmm1      # ea
    # eb = bD*0.5*u2b + bRhoe
    vmovsd (%rbp), %xmm4               # bD
    vmulsd Cp5(%rip), %xmm4, %xmm4
    vmovsd 8(%rbp), %xmm5
    vmulsd %xmm5, %xmm5, %xmm5
    vmovsd 16(%rbp), %xmm6
    vmulsd %xmm6, %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd 24(%rbp), %xmm6
    vmulsd %xmm6, %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5         # u2b
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd 48(%rbp), %xmm4, %xmm4      # eb
    # F[0] += avisc*(aD - bD)
    vmovsd -56(%rbp), %xmm7
    vsubsd (%rbp), %xmm7, %xmm7
    vmulsd %xmm0, %xmm7, %xmm7
    vmovsd (%rdi), %xmm8
    vaddsd %xmm7, %xmm8, %xmm8
    vmovsd %xmm8, (%rdi)
    # F[1] += avisc*(aD*aVX - bD*bVX)
    vmovsd -56(%rbp), %xmm7
    vmulsd -48(%rbp), %xmm7, %xmm7
    vmovsd (%rbp), %xmm8
    vmulsd 8(%rbp), %xmm8, %xmm8
    vsubsd %xmm8, %xmm7, %xmm7
    vmulsd %xmm0, %xmm7, %xmm7
    vmovsd 8(%rdi), %xmm8
    vaddsd %xmm7, %xmm8, %xmm8
    vmovsd %xmm8, 8(%rdi)
    # F[2]
    vmovsd -56(%rbp), %xmm7
    vmulsd -40(%rbp), %xmm7, %xmm7
    vmovsd (%rbp), %xmm8
    vmulsd 16(%rbp), %xmm8, %xmm8
    vsubsd %xmm8, %xmm7, %xmm7
    vmulsd %xmm0, %xmm7, %xmm7
    vmovsd 16(%rdi), %xmm8
    vaddsd %xmm7, %xmm8, %xmm8
    vmovsd %xmm8, 16(%rdi)
    # F[3]
    vmovsd -56(%rbp), %xmm7
    vmulsd -32(%rbp), %xmm7, %xmm7
    vmovsd (%rbp), %xmm8
    vmulsd 24(%rbp), %xmm8, %xmm8
    vsubsd %xmm8, %xmm7, %xmm7
    vmulsd %xmm0, %xmm7, %xmm7
    vmovsd 24(%rdi), %xmm8
    vaddsd %xmm7, %xmm8, %xmm8
    vmovsd %xmm8, 24(%rdi)
    # F[4] += avisc*(ea - eb)
    vsubsd %xmm4, %xmm1, %xmm7         # ea - eb
    vmulsd %xmm0, %xmm7, %xmm7
    vmovsd 32(%rdi), %xmm8
    vaddsd %xmm7, %xmm8, %xmm8
    vmovsd %xmm8, 32(%rdi)
    jmp    .Lcopy

.Lskip:
.Lcopy:
    # prevp <- qp (7 doubles)
    vmovups 56(%rsp), %xmm0
    vmovups %xmm0, 112(%rsp)
    vmovups 88(%rsp), %xmm0
    vmovups %xmm0, 144(%rsp)
    vmovsd 104(%rsp), %xmm0
    vmovsd %xmm0, 160(%rsp)

    inc    %rbx
    cmp    %r14, %rbx
    jle    .Lloop

    add    $648, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size spark_faceflux, .-spark_faceflux

    .section .rodata
C0:    .double 0.0
C1:    .double 1.0
C2:    .double 2.0
C3:    .double 3.0
C4:    .double 4.0
C5:    .double 5.0
C6:    .double 6.0
C7:    .double 7.0
C11:   .double 11.0
C12:   .double 12.0
C13:   .double 13.0
Cp5:   .double 0.5
C025:  .double 0.25
C01:   .double 0.1
C06:   .double 0.6
C03:   .double 0.3
C085:  .double 0.85
C075:  .double 0.75
C1E99: .double 1e-99
C1E36: .double 1e-36
    .balign 16
ABSM:  .quad 0x7fffffffffffffff
       .quad 0x7fffffffffffffff
SIGNM: .quad 0x8000000000000000
       .quad 0x8000000000000000

    .section .note.GNU-stack,"",@progbits
