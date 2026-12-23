# ni_faceflux - x86-64 System V, GNU as, AT&T syntax, SSE2 only.
# void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
#                  double tiny, double smalldens, double smallpres,
#                  double cvisc, double *flux)

    .text
    .globl ni_faceflux
    .type  ni_faceflux, @function

ni_faceflux:
    push %rbp
    mov  %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %rbx                # n
    mov  %rsi, %r12                # q
    mov  %r8,  %r13                # flux
    mov  %rdx, %r14                # shock

    # frame: 448 bytes constants+scratch, then 120*(n+2) per-cell data
    lea  2(%rdi), %rax             # n+2
    imul $120, %rax, %rax
    add  $448, %rax
    add  $15, %rax
    and  $-16, %rax
    sub  %rax, %rsp

    movsd %xmm0, (%rsp)            # tiny
    movsd %xmm1, 8(%rsp)           # smalldens
    movsd %xmm2, 16(%rsp)          # smallpres
    movsd %xmm3, 24(%rsp)          # cvisc
    mov   %rcx, 32(%rsp)           # hybrid

    lea  448(%rsp), %r15           # per-cell data base (stride 120):
    #   +0   : flat       +8..63  : left[0..6]    +64..119 : right[0..6]
    lea  2(%rbx), %rdi             # loop limit n+2

# ---------------- 1. flattening coefficients ----------------
    xor  %ecx, %ecx                # j = 0 .. n+1   (c = j-1)
    xor  %eax, %eax                # rax = 56*j
    xor  %edx, %edx                # rdx = 120*j
.Ls1loop:
    lea  (%r12,%rax), %r9          # P = q + 56*j
    movsd 200(%r9), %xmm3          # p[c+1]
    subsd 88(%r9), %xmm3           # - p[c-1]
    andpd absM(%rip), %xmm3        # d1
    movsd 256(%r9), %xmm2          # p[c+2]
    subsd 32(%r9), %xmm2           # - p[c-2]
    andpd absM(%rip), %xmm2
    maxsd v1e99(%rip), %xmm2       # max(d2, 1e-99)
    movapd %xmm3, %xmm1
    divsd %xmm2, %xmm1             # b
    movsd 152(%r9), %xmm5          # gamma[c]
    mulsd 144(%r9), %xmm5          # * p[c]
    movapd %xmm3, %xmm4
    divsd %xmm5, %xmm4             # z
    movsd v085(%rip), %xmm5
    subsd %xmm1, %xmm5
    divsd v010(%rip), %xmm5
    minsd v1(%rip), %xmm5
    maxsd v0(%rip), %xmm5          # a
    movsd 176(%r9), %xmm6          # u[c+1]
    comisd 120(%r9), %xmm6         # u[c+1] < u[c] ?
    jae .Ls1g1
    movsd v075(%rip), %xmm7
    subsd %xmm4, %xmm7
    divsd v050(%rip), %xmm7
    minsd v1(%rip), %xmm7
    maxsd %xmm5, %xmm7             # g = max(a, ...)
    jmp  .Ls1fs
.Ls1g1:
    movsd v1(%rip), %xmm7
.Ls1fs:
    minsd v1(%rip), %xmm7
    movsd %xmm7, (%r15,%rdx)       # flat[j]
    add  $56, %rax
    add  $120, %rdx
    inc  %rcx
    cmp  %rdi, %rcx
    jb   .Ls1loop

# ---------------- 2. WENO face states ----------------
    xor  %ecx, %ecx
    xor  %eax, %eax
    xor  %edx, %edx
.Ls2j:
    lea  (%r12,%rax), %r9          # P
    lea  (%r15,%rdx), %r11         # cell data block
    xor  %r10d, %r10d              # r10 = 8*k
.Ls2k:
    movsd (%r9,%r10), %xmm0        # s0
    movsd 56(%r9,%r10), %xmm1      # s1
    movsd 112(%r9,%r10), %xmm2     # s2
    movsd 168(%r9,%r10), %xmm3     # s3
    movsd 224(%r9,%r10), %xmm4     # s4

    # R1 = (2s0 - 7s1 + 11s2)/6
    movapd %xmm0, %xmm11
    addsd %xmm0, %xmm11
    movapd %xmm1, %xmm12
    mulsd v7(%rip), %xmm12
    subsd %xmm12, %xmm11
    movapd %xmm2, %xmm12
    mulsd v11(%rip), %xmm12
    addsd %xmm12, %xmm11
    divsd v6(%rip), %xmm11
    movapd %xmm11, %xmm5           # R1
    # R2 = (-s1 + 5s2 + 2s3)/6
    movapd %xmm2, %xmm11
    mulsd v5(%rip), %xmm11
    movapd %xmm3, %xmm12
    addsd %xmm3, %xmm12
    subsd %xmm1, %xmm11
    addsd %xmm12, %xmm11
    divsd v6(%rip), %xmm11
    movapd %xmm11, %xmm6           # R2
    # R3 = (2s2 + 5s3 - s4)/6
    movapd %xmm2, %xmm11
    addsd %xmm2, %xmm11
    movapd %xmm3, %xmm12
    mulsd v5(%rip), %xmm12
    addsd %xmm12, %xmm11
    subsd %xmm4, %xmm11
    divsd v6(%rip), %xmm11
    movapd %xmm11, %xmm7           # R3
    # L1 = (-s0 + 5s1 + 2s2)/6
    movapd %xmm1, %xmm11
    mulsd v5(%rip), %xmm11
    movapd %xmm2, %xmm12
    addsd %xmm2, %xmm12
    subsd %xmm0, %xmm11
    addsd %xmm12, %xmm11
    divsd v6(%rip), %xmm11
    movapd %xmm11, %xmm8           # L1
    # L2 = (2s1 + 5s2 - s3)/6
    movapd %xmm1, %xmm11
    addsd %xmm1, %xmm11
    movapd %xmm2, %xmm12
    mulsd v5(%rip), %xmm12
    addsd %xmm12, %xmm11
    subsd %xmm3, %xmm11
    divsd v6(%rip), %xmm11
    movapd %xmm11, %xmm9           # L2
    # L3 = (11s2 - 7s3 + 2s4)/6
    movapd %xmm2, %xmm11
    mulsd v11(%rip), %xmm11
    movapd %xmm3, %xmm12
    mulsd v7(%rip), %xmm12
    subsd %xmm12, %xmm11
    movapd %xmm4, %xmm12
    addsd %xmm4, %xmm12
    addsd %xmm12, %xmm11
    divsd v6(%rip), %xmm11
    movapd %xmm11, %xmm10          # L3

    # b1
    movapd %xmm0, %xmm11
    movapd %xmm1, %xmm12
    addsd %xmm1, %xmm12
    subsd %xmm12, %xmm11           # s0-2s1
    addsd %xmm2, %xmm11            # t1
    movapd %xmm1, %xmm12
    mulsd v4(%rip), %xmm12         # 4s1
    movapd %xmm2, %xmm13
    mulsd v3(%rip), %xmm13         # 3s2
    movapd %xmm0, %xmm14
    subsd %xmm12, %xmm14
    addsd %xmm13, %xmm14           # q1
    mulsd %xmm11, %xmm11
    mulsd v13_12(%rip), %xmm11
    mulsd %xmm14, %xmm14
    mulsd v25(%rip), %xmm14
    addsd %xmm14, %xmm11           # b1
    # b2
    movapd %xmm1, %xmm0            # (s0 no longer needed)
    movapd %xmm2, %xmm12
    addsd %xmm2, %xmm12
    subsd %xmm12, %xmm0            # s1-2s2
    addsd %xmm3, %xmm0             # t2
    movapd %xmm1, %xmm13
    subsd %xmm3, %xmm13            # q2
    mulsd %xmm0, %xmm0
    mulsd v13_12(%rip), %xmm0
    mulsd %xmm13, %xmm13
    mulsd v25(%rip), %xmm13
    addsd %xmm13, %xmm0            # b2
    # b3
    movapd %xmm3, %xmm1            # (s1 no longer needed)
    addsd %xmm3, %xmm1             # 2s3
    movapd %xmm2, %xmm12
    subsd %xmm1, %xmm12
    addsd %xmm4, %xmm12            # t3
    movapd %xmm2, %xmm1
    mulsd v3(%rip), %xmm1          # 3s2
    movapd %xmm3, %xmm13
    mulsd v4(%rip), %xmm13         # 4s3
    subsd %xmm13, %xmm1
    addsd %xmm4, %xmm1             # q3
    mulsd %xmm12, %xmm12
    mulsd v13_12(%rip), %xmm12
    mulsd %xmm1, %xmm1
    mulsd v25(%rip), %xmm1
    addsd %xmm1, %xmm12            # b3

    # tau and smoothness weights
    movapd %xmm11, %xmm1
    subsd %xmm12, %xmm1
    andpd absM(%rip), %xmm1        # tau
    movapd %xmm11, %xmm13
    addsd vez(%rip), %xmm13
    movapd %xmm1, %xmm15
    divsd %xmm13, %xmm15
    addsd v1(%rip), %xmm15         # c1
    movapd %xmm0, %xmm13
    addsd vez(%rip), %xmm13
    movapd %xmm1, %xmm4            # (s4 no longer needed)
    divsd %xmm13, %xmm4
    addsd v1(%rip), %xmm4          # c2
    movapd %xmm12, %xmm13
    addsd vez(%rip), %xmm13
    movapd %xmm1, %xmm3            # (s3 no longer needed)
    divsd %xmm13, %xmm3
    addsd v1(%rip), %xmm3          # c3

    # right weights (0.1,0.6,0.3)*c, normalized
    movapd %xmm15, %xmm1
    mulsd v01(%rip), %xmm1
    movapd %xmm4, %xmm11
    mulsd v06(%rip), %xmm11
    movapd %xmm3, %xmm12
    mulsd v03(%rip), %xmm12
    movapd %xmm1, %xmm13
    addsd %xmm11, %xmm13
    addsd %xmm12, %xmm13
    divsd %xmm13, %xmm1
    divsd %xmm13, %xmm11
    divsd %xmm13, %xmm12
    mulsd %xmm5, %xmm1
    mulsd %xmm6, %xmm11
    mulsd %xmm7, %xmm12
    addsd %xmm11, %xmm1
    addsd %xmm12, %xmm1            # r
    # left weights (0.3,0.6,0.1)*c, normalized
    movapd %xmm15, %xmm0
    mulsd v03(%rip), %xmm0
    movapd %xmm4, %xmm11
    mulsd v06(%rip), %xmm11
    movapd %xmm3, %xmm13
    mulsd v01(%rip), %xmm13
    movapd %xmm0, %xmm14
    addsd %xmm11, %xmm14
    addsd %xmm13, %xmm14
    divsd %xmm14, %xmm0
    divsd %xmm14, %xmm11
    divsd %xmm14, %xmm13
    mulsd %xmm8, %xmm0
    mulsd %xmm9, %xmm11
    mulsd %xmm10, %xmm13
    addsd %xmm11, %xmm0
    addsd %xmm13, %xmm0            # l

    # flattening blend toward the centered value s2
    movsd (%r11), %xmm11           # flat[c]
    movsd v1(%rip), %xmm12
    subsd %xmm11, %xmm12           # 1-flat
    mulsd %xmm11, %xmm0
    movapd %xmm2, %xmm13
    mulsd %xmm12, %xmm13
    addsd %xmm13, %xmm0            # l
    mulsd %xmm11, %xmm1
    movapd %xmm2, %xmm13
    mulsd %xmm12, %xmm13
    addsd %xmm13, %xmm1            # r

    # monotonic check: (r-s2)*(s2-l) <= 0 -> l = r = s2
    movapd %xmm1, %xmm4
    subsd %xmm2, %xmm4
    movapd %xmm2, %xmm3
    subsd %xmm0, %xmm3
    mulsd %xmm3, %xmm4
    comisd v0(%rip), %xmm4
    jbe  .Ls2fix
    jmp  .Ls2store
.Ls2fix:
    movapd %xmm2, %xmm0
    movapd %xmm2, %xmm1
.Ls2store:
    movsd %xmm0, 8(%r11,%r10)      # left[c][k]
    movsd %xmm1, 64(%r11,%r10)     # right[c][k]

    add  $8, %r10
    cmp  $56, %r10
    jb   .Ls2k

    # clamp rho and p of both reconstructed states
    movsd 8(%r11), %xmm0
    maxsd 8(%rsp), %xmm0
    movsd %xmm0, 8(%r11)
    movsd 64(%r11), %xmm0
    maxsd 8(%rsp), %xmm0
    movsd %xmm0, 64(%r11)
    movsd 40(%r11), %xmm0
    maxsd 16(%rsp), %xmm0
    movsd %xmm0, 40(%r11)
    movsd 96(%r11), %xmm0
    maxsd 16(%rsp), %xmm0
    movsd %xmm0, 96(%r11)

    add  $56, %rax
    add  $120, %rdx
    inc  %rcx
    cmp  %rdi, %rcx
    jb   .Ls2j

# ---------------- 3+4. Riemann flux and artificial viscosity ----------------
    xor  %ecx, %ecx                # f = 0..n
    xor  %edx, %edx                # rdx = 120*f
    xor  %r11d, %r11d              # r11 = 40*f
    lea  1(%rbx), %rdi             # limit n+1
.Ls3loop:
    # face state addresses:
    #   L = right[f-1] : block j=f   : (r15,rdx)+64+8k
    #   R = left[f]    : block j=f+1 : (r15,rdx)+120+8+8k
    movsd 64(%r15,%rdx), %xmm0     # rhoL
    minsd 128(%r15,%rdx), %xmm0    # rhoR
    minsd 96(%r15,%rdx), %xmm0     # pL
    minsd 160(%r15,%rdx), %xmm0    # pR
    comisd (%rsp), %xmm0           # min < tiny ?
    jb   .Ls3zero

    movsd 72(%r15,%rdx), %xmm10    # uL
    movsd 136(%r15,%rdx), %xmm11   # uR
    movsd 96(%r15,%rdx), %xmm12    # pL
    movsd 160(%r15,%rdx), %xmm13   # pR
    movsd 64(%r15,%rdx), %xmm14    # rhoL
    movsd 128(%r15,%rdx), %xmm15   # rhoR

    movsd 104(%r15,%rdx), %xmm0    # gammaL
    mulsd %xmm12, %xmm0
    divsd %xmm14, %xmm0
    sqrtsd %xmm0, %xmm0            # cL
    movsd 168(%r15,%rdx), %xmm1    # gammaR
    mulsd %xmm13, %xmm1
    divsd %xmm15, %xmm1
    sqrtsd %xmm1, %xmm1            # cR

    movapd %xmm10, %xmm2
    subsd %xmm0, %xmm2             # uL-cL
    movapd %xmm11, %xmm3
    subsd %xmm1, %xmm3             # uR-cR
    minsd %xmm3, %xmm2
    movapd %xmm2, %xmm8            # SL
    movapd %xmm10, %xmm2
    addsd %xmm0, %xmm2             # uL+cL
    movapd %xmm11, %xmm3
    addsd %xmm1, %xmm3             # uR+cR
    maxsd %xmm3, %xmm2
    movapd %xmm2, %xmm9            # SR

    # UL -> (rsp)64..96
    movsd %xmm14, 64(%rsp)
    movapd %xmm14, %xmm5
    mulsd %xmm10, %xmm5
    movsd %xmm5, 72(%rsp)          # UL1 = rhoL*uL
    movsd 80(%r15,%rdx), %xmm6     # vL
    mulsd %xmm14, %xmm6
    movsd %xmm6, 80(%rsp)          # UL2
    movsd 88(%r15,%rdx), %xmm6     # wL
    mulsd %xmm14, %xmm6
    movsd %xmm6, 88(%rsp)          # UL3
    movapd %xmm10, %xmm5
    mulsd %xmm10, %xmm5
    movsd 80(%r15,%rdx), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd 88(%r15,%rdx), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    mulsd v05(%rip), %xmm5
    mulsd %xmm14, %xmm5
    addsd 112(%r15,%rdx), %xmm5    # + reL
    movsd %xmm5, 96(%rsp)          # UL4
    # UR -> (rsp)104..136
    movsd %xmm15, 104(%rsp)
    movapd %xmm15, %xmm5
    mulsd %xmm11, %xmm5
    movsd %xmm5, 112(%rsp)         # UR1
    movsd 144(%r15,%rdx), %xmm6    # vR
    mulsd %xmm15, %xmm6
    movsd %xmm6, 120(%rsp)         # UR2
    movsd 152(%r15,%rdx), %xmm6    # wR
    mulsd %xmm15, %xmm6
    movsd %xmm6, 128(%rsp)         # UR3
    movapd %xmm11, %xmm5
    mulsd %xmm11, %xmm5
    movsd 144(%r15,%rdx), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    movsd 152(%r15,%rdx), %xmm6
    mulsd %xmm6, %xmm6
    addsd %xmm6, %xmm5
    mulsd v05(%rip), %xmm5
    mulsd %xmm15, %xmm5
    addsd 176(%r15,%rdx), %xmm5    # + reR
    movsd %xmm5, 136(%rsp)         # UR4
    # FL -> (rsp)144..184
    movsd 72(%rsp), %xmm5
    movsd %xmm5, 144(%rsp)         # FL0
    movapd %xmm5, %xmm6
    mulsd %xmm10, %xmm6
    addsd %xmm12, %xmm6
    movsd %xmm6, 152(%rsp)         # FL1
    movsd 80(%rsp), %xmm6
    mulsd %xmm10, %xmm6
    movsd %xmm6, 160(%rsp)         # FL2
    movsd 88(%rsp), %xmm6
    mulsd %xmm10, %xmm6
    movsd %xmm6, 168(%rsp)         # FL3
    movsd 96(%rsp), %xmm6
    addsd %xmm12, %xmm6
    mulsd %xmm10, %xmm6
    movsd %xmm6, 176(%rsp)         # FL4
    # FR -> (rsp)184..224
    movsd 112(%rsp), %xmm5
    movsd %xmm5, 184(%rsp)         # FR0
    movapd %xmm5, %xmm6
    mulsd %xmm11, %xmm6
    addsd %xmm13, %xmm6
    movsd %xmm6, 192(%rsp)         # FR1
    movsd 120(%rsp), %xmm6
    mulsd %xmm11, %xmm6
    movsd %xmm6, 200(%rsp)         # FR2
    movsd 128(%rsp), %xmm6
    mulsd %xmm11, %xmm6
    movsd %xmm6, 208(%rsp)         # FR3
    movsd 136(%rsp), %xmm6
    addsd %xmm13, %xmm6
    mulsd %xmm11, %xmm6
    movsd %xmm6, 216(%rsp)         # FR4

    # routing
    cmpq $0, 32(%rsp)              # hybrid != 0 ?
    je   .Ls3std
    mov  (%r14,%rcx,8), %rax       # shock[f]   (cell f-1)
    or   8(%r14,%rcx,8), %rax      # shock[f+1] (cell f)
    jnz  .Ls3hyb
.Ls3std:
    comisd v0(%rip), %xmm8         # SL >= 0 -> FL
    jae  .Ls3L
    comisd v0(%rip), %xmm9         # SR < 0 -> FR
    jb   .Ls3R
    jmp  .Ls3hllc
.Ls3hyb:
    comisd v0(%rip), %xmm8         # SL > 0 -> FL
    ja   .Ls3L
    comisd v0(%rip), %xmm9         # SR < 0 -> FR
    jb   .Ls3R
    jmp  .Ls3hll
.Ls3L:
    lea  144(%rsp), %r10
    jmp  .Ls3copy
.Ls3R:
    lea  184(%rsp), %r10
.Ls3copy:
    movsd (%r10), %xmm0
    movsd %xmm0, (%r13,%r11)
    movsd 8(%r10), %xmm0
    movsd %xmm0, 8(%r13,%r11)
    movsd 16(%r10), %xmm0
    movsd %xmm0, 16(%r13,%r11)
    movsd 24(%r10), %xmm0
    movsd %xmm0, 24(%r13,%r11)
    movsd 32(%r10), %xmm0
    movsd %xmm0, 32(%r13,%r11)
    jmp  .Ls3visc
.Ls3zero:
    pxor %xmm0, %xmm0
    movsd %xmm0, (%r13,%r11)
    movsd %xmm0, 8(%r13,%r11)
    movsd %xmm0, 16(%r13,%r11)
    movsd %xmm0, 24(%r13,%r11)
    movsd %xmm0, 32(%r13,%r11)
    jmp  .Ls3visc

.Ls3hll:
    movapd %xmm9, %xmm12
    mulsd %xmm8, %xmm12            # SR*SL
    movapd %xmm9, %xmm13
    subsd %xmm8, %xmm13            # SR-SL
    # v=0
    movsd 144(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    movsd 184(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd 104(%rsp), %xmm1
    subsd 64(%rsp), %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, (%r13,%r11)
    # v=1
    movsd 152(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    movsd 192(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd 112(%rsp), %xmm1
    subsd 72(%rsp), %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, 8(%r13,%r11)
    # v=2
    movsd 160(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    movsd 200(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd 120(%rsp), %xmm1
    subsd 80(%rsp), %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, 16(%r13,%r11)
    # v=3
    movsd 168(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    movsd 208(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd 128(%rsp), %xmm1
    subsd 88(%rsp), %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, 24(%r13,%r11)
    # v=4
    movsd 176(%rsp), %xmm0
    mulsd %xmm9, %xmm0
    movsd 216(%rsp), %xmm1
    mulsd %xmm8, %xmm1
    subsd %xmm1, %xmm0
    movsd 136(%rsp), %xmm1
    subsd 96(%rsp), %xmm1
    mulsd %xmm12, %xmm1
    addsd %xmm1, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, 32(%r13,%r11)
    jmp  .Ls3visc

.Ls3hllc:
    movapd %xmm8, %xmm0
    subsd %xmm10, %xmm0
    mulsd %xmm14, %xmm0            # lm = rhoL*(SL-uL)
    movapd %xmm9, %xmm1
    subsd %xmm11, %xmm1
    mulsd %xmm15, %xmm1            # rm = rhoR*(SR-uR)
    movapd %xmm1, %xmm2
    subsd %xmm0, %xmm2             # rm-lm
    movapd %xmm1, %xmm3
    mulsd %xmm11, %xmm3            # rm*uR
    movapd %xmm0, %xmm4
    mulsd %xmm10, %xmm4            # lm*uL
    subsd %xmm4, %xmm3
    addsd %xmm12, %xmm3
    subsd %xmm13, %xmm3
    divsd %xmm2, %xmm3             # qs
    movapd %xmm3, %xmm4
    subsd %xmm10, %xmm4
    mulsd %xmm0, %xmm4
    addsd %xmm12, %xmm4            # ps
    comisd v0(%rip), %xmm3         # qs >= 0 ?
    jb   .Ls3qsng
    movapd %xmm8, %xmm5            # S = SL, K = L
    movapd %xmm10, %xmm6           # uK
    mov  $64, %r8d                 # U_K base
    mov  $144, %r9d                # F_K base
    movapd %xmm12, %xmm15          # pK
    jmp  .Ls3hcm
.Ls3qsng:
    movapd %xmm9, %xmm5            # S = SR, K = R
    movapd %xmm11, %xmm6           # uK
    mov  $104, %r8d
    mov  $184, %r9d
    movapd %xmm13, %xmm15          # pK
.Ls3hcm:
    movapd %xmm5, %xmm7
    subsd %xmm6, %xmm7             # nk = S - uK
    movapd %xmm5, %xmm10
    subsd %xmm3, %xmm10            # dk = S - qs
    # v=0 : F0 = FK0 + S*(Us0 - UK0), Us0 = rhoK*nk/dk
    movsd (%rsp,%r8), %xmm0        # rhoK
    mulsd %xmm7, %xmm0
    divsd %xmm10, %xmm0            # Us0
    movapd %xmm0, %xmm8            # save Us0
    movsd (%rsp,%r9), %xmm1        # FK0
    movsd (%rsp,%r8), %xmm2        # UK0
    subsd %xmm2, %xmm0
    mulsd %xmm5, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r13,%r11)
    # v=1 : Us1 = Us0*qs
    movapd %xmm8, %xmm0
    mulsd %xmm3, %xmm0
    movsd 8(%rsp,%r9), %xmm1
    movsd 8(%rsp,%r8), %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm5, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, 8(%r13,%r11)
    # v=2 : Us2 = UK2*nk/dk
    movsd 16(%rsp,%r8), %xmm0
    mulsd %xmm7, %xmm0
    divsd %xmm10, %xmm0
    movsd 16(%rsp,%r9), %xmm1
    movsd 16(%rsp,%r8), %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm5, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, 16(%r13,%r11)
    # v=3 : Us3 = UK3*nk/dk
    movsd 24(%rsp,%r8), %xmm0
    mulsd %xmm7, %xmm0
    divsd %xmm10, %xmm0
    movsd 24(%rsp,%r9), %xmm1
    movsd 24(%rsp,%r8), %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm5, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, 24(%r13,%r11)
    # v=4 : Us4 = (UK4*nk + ps*qs - pK*uK)/dk
    movsd 32(%rsp,%r8), %xmm0
    mulsd %xmm7, %xmm0
    movapd %xmm4, %xmm1
    mulsd %xmm3, %xmm1             # ps*qs
    addsd %xmm1, %xmm0
    movapd %xmm15, %xmm1
    mulsd %xmm6, %xmm1             # pK*uK
    subsd %xmm1, %xmm0
    divsd %xmm10, %xmm0
    movsd 32(%rsp,%r9), %xmm1
    movsd 32(%rsp,%r8), %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm5, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, 32(%r13,%r11)
    jmp  .Ls3visc

# artificial viscosity: A = cell f-1, B = cell f
.Ls3visc:
    imul $56, %rcx, %rax
    lea  112(%r12,%rax), %rsi      # A base (cell f-1)
    movsd 8(%rsi), %xmm0
    subsd 64(%rsi), %xmm0          # uA - uB
    maxsd v0(%rip), %xmm0
    mulsd 24(%rsp), %xmm0          # nu = cvisc*max(uA-uB,0)
    # v=0
    movsd (%rsi), %xmm1
    subsd 56(%rsi), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r13,%r11), %xmm1
    movsd %xmm1, (%r13,%r11)
    # v=1
    movsd (%rsi), %xmm1
    mulsd 8(%rsi), %xmm1
    movsd 56(%rsi), %xmm2
    mulsd 64(%rsi), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 8(%r13,%r11), %xmm1
    movsd %xmm1, 8(%r13,%r11)
    # v=2
    movsd (%rsi), %xmm1
    mulsd 16(%rsi), %xmm1
    movsd 56(%rsi), %xmm2
    mulsd 72(%rsi), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 16(%r13,%r11), %xmm1
    movsd %xmm1, 16(%r13,%r11)
    # v=3
    movsd (%rsi), %xmm1
    mulsd 24(%rsi), %xmm1
    movsd 56(%rsi), %xmm2
    mulsd 80(%rsi), %xmm2
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 24(%r13,%r11), %xmm1
    movsd %xmm1, 24(%r13,%r11)
    # v=4
    movsd 8(%rsi), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rsi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rsi), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd v05(%rip), %xmm1
    mulsd (%rsi), %xmm1
    addsd 48(%rsi), %xmm1          # CA4
    movsd 64(%rsi), %xmm2
    mulsd %xmm2, %xmm2
    movsd 72(%rsi), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd 80(%rsi), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    mulsd v05(%rip), %xmm2
    mulsd 56(%rsi), %xmm2
    addsd 104(%rsi), %xmm2         # CB4
    subsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    addsd 32(%r13,%r11), %xmm1
    movsd %xmm1, 32(%r13,%r11)

    inc  %rcx
    add  $120, %rdx
    add  $40, %r11
    cmp  %rdi, %rcx
    jb   .Ls3loop

    lea  -40(%rbp), %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .align 16
absM:      .quad 0x7fffffffffffffff
           .quad 0x7fffffffffffffff
v05:       .double 0.5
v0:        .double 0.0
v1:        .double 1.0
v6:        .double 6.0
v7:        .double 7.0
v11:       .double 11.0
v5:        .double 5.0
v4:        .double 4.0
v3:        .double 3.0
v13_12:    .quad 0x3ff1555555555555      # 13.0/12.0
v25:       .double 0.25
v01:       .double 0.1
v06:       .double 0.6
v03:       .double 0.3
vez:       .double 1e-36
v1e99:     .double 1e-99
v085:      .double 0.85
v010:      .double 0.1
v075:      .double 0.75
v050:      .double 0.5
