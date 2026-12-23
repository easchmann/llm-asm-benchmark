# spark_faceflux -- x86-64 GNU assembler, AT&T syntax, System V ABI
# Hybrid WENO reconstruction + HLLC/HLL Riemann solver + artificial viscosity.
# Scalar SSE2 double math; no calls; no AVX-512.

    .text
    .globl spark_faceflux
    .type  spark_faceflux, @function

# Stack frame layout (offsets from %rsp):
#   prevp[7]      : 0..55        qm[7]        : 56..111    qp[7]     : 112..167
#   UL[5]         : 168..207     UR[5]        : 208..247
#   FL[5]         : 248..287     FR[5]        : 288..327   US[5]     : 328..367
#   tiny          : 368          smalldens    : 376        smallpres : 384
#   cvisc         : 392          flatten f    : 400        b1        : 408
#   b2            : 416          b3           : 424        (1-f)     : 432
#   SL            : 440          SR           : 448        nL        : 456
#   nR            : 464          qs           : 472        ps        : 480
#   p*state*u     : 488          k=2/6        : 496        k=-7/6    : 504
#   k=11/6        : 512          k=-1/6       : 520        k=5/6     : 528
#   k=13/12       : 536

spark_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $552, %rsp

    mov  %rdi, %rbx              # n
    mov  %rsi, %r12              # q
    mov  %rdx, %r13              # shock
    mov  %rcx, %r14              # hybrid
    mov  %r8,  %r15              # flux
    movsd %xmm0, 368(%rsp)       # tiny
    movsd %xmm1, 376(%rsp)       # smalldens
    movsd %xmm2, 384(%rsp)       # smallpres
    movsd %xmm3, 392(%rsp)       # cvisc

    # exact compile-time WENO constants
    movsd LC2(%rip), %xmm0
    movsd LC6(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 496(%rsp)       # 2.0/6.0
    movsd LCm7(%rip), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 504(%rsp)       # -7.0/6.0
    movsd LC11(%rip), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 512(%rsp)       # 11.0/6.0
    movsd LCm1(%rip), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 520(%rsp)       # -1.0/6.0
    movsd LC5(%rip), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 528(%rsp)       # 5.0/6.0
    movsd LC13(%rip), %xmm0
    movsd LC12(%rip), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 536(%rsp)       # 13.0/12.0

    mov  $-1, %rbp               # c = -1
.Lloop:
    # rax = &Q(c,0) = q + 56*c + 224
    mov  %rbp, %rdx
    shl  $3, %rdx                # 8c
    mov  %rdx, %rsi
    shl  $3, %rsi                # 64c
    sub  %rdx, %rsi              # 56c
    lea  (%r12,%rsi), %rax
    add  $224, %rax

    # ---------------- flattening(q, c) ----------------
    movsd L1(%rip), %xmm0        # m = 1.0
    lea  -56(%rax), %rdx         # rdx = &Q(c-1,0)
    mov  $3, %ecx                # ii = c-1, c, c+1
.Lflat:
    movsd 88(%rdx), %xmm1        # P(ii+1)
    subsd -24(%rdx), %xmm1       # dp = P(ii+1)-P(ii-1)
    movapd %xmm1, %xmm2
    andpd LABS(%rip), %xmm2      # ad = |dp|
    movsd 144(%rdx), %xmm3       # P(ii+2)
    subsd -80(%rdx), %xmm3       # dp2 = P(ii+2)-P(ii-2)
    movapd %xmm3, %xmm4
    andpd LABS(%rip), %xmm4      # ad2 = |dp2|
    movsd L1E99(%rip), %xmm5
    maxsd %xmm5, %xmm4           # max(ad2, 1e-99)
    movapd %xmm2, %xmm1
    divsd %xmm4, %xmm1           # beta
    movsd L085(%rip), %xmm3
    subsd L075(%rip), %xmm3      # 0.85-0.75
    movsd L085(%rip), %xmm4
    subsd %xmm1, %xmm4           # 0.85-beta
    divsd %xmm3, %xmm4           # f
    movsd L1(%rip), %xmm5
    minsd %xmm5, %xmm4           # f = min(f,1)
    xorps %xmm5, %xmm5
    maxsd %xmm5, %xmm4           # f = max(f,0)
    movsd 40(%rdx), %xmm3        # gamma(ii)
    mulsd 32(%rdx), %xmm3        # *P(ii)
    movapd %xmm2, %xmm1          # ad
    divsd %xmm3, %xmm1           # z = ad/(gamma*P)
    movsd 64(%rdx), %xmm3        # u(ii+1)
    comisd -48(%rdx), %xmm3      # u(ii+1) vs u(ii-1)
    jae 2f
    movsd L075(%rip), %xmm3
    subsd %xmm1, %xmm3           # 0.75-z
    mulsd LC2(%rip), %xmm3       # /(0.75-0.25) = *2
    movsd L1(%rip), %xmm1
    minsd %xmm1, %xmm3
    xorps %xmm1, %xmm1
    maxsd %xmm1, %xmm3           # fz clamped
    maxsd %xmm3, %xmm4           # f = max(f, fz)
    jmp 3f
2:  movsd L1(%rip), %xmm4        # f = 1.0
3:  minsd %xmm4, %xmm0           # m = min(m, f)
    add  $56, %rdx
    dec  %ecx
    jnz  .Lflat
    movsd %xmm0, 400(%rsp)       # f
    movsd L1(%rip), %xmm0
    subsd 400(%rsp), %xmm0
    movsd %xmm0, 432(%rsp)       # 1-f

    # ---------------- reconstruct(q, c, f, ...) ----------------
    xor  %ecx, %ecx              # v = 0
.Lrec:
    lea  (%rax,%rcx,8), %rdx     # rdx = &Q(c,v)
    # b1 (raw)
    movsd -56(%rdx), %xmm0
    addsd -56(%rdx), %xmm0       # 2*s1
    movsd -112(%rdx), %xmm1      # s0
    subsd %xmm0, %xmm1
    addsd (%rdx), %xmm1          # t = s0-2*s1+s2
    movsd -112(%rdx), %xmm2      # s0
    movapd %xmm0, %xmm3
    addsd %xmm0, %xmm3           # 4*s1
    subsd %xmm3, %xmm2
    movsd (%rdx), %xmm4          # s2
    mulsd LC3(%rip), %xmm4       # 3*s2
    addsd %xmm4, %xmm2           # u = s0-4*s1+3*s2
    movapd %xmm1, %xmm4
    mulsd %xmm1, %xmm4
    mulsd 536(%rsp), %xmm4       # 13/12*t*t
    movapd %xmm2, %xmm5
    mulsd %xmm2, %xmm5
    mulsd LQTR(%rip), %xmm5      # 0.25*u*u
    addsd %xmm5, %xmm4
    movsd %xmm4, 408(%rsp)       # b1 raw
    # b2 (raw)
    movsd (%rdx), %xmm0
    addsd (%rdx), %xmm0          # 2*s2
    movsd -56(%rdx), %xmm1       # s1
    subsd %xmm0, %xmm1
    addsd 56(%rdx), %xmm1        # t = s1-2*s2+s3
    movsd -56(%rdx), %xmm2       # s1
    subsd 56(%rdx), %xmm2        # u = s1-s3
    movapd %xmm1, %xmm3
    mulsd %xmm1, %xmm3
    mulsd 536(%rsp), %xmm3
    movapd %xmm2, %xmm5
    mulsd %xmm2, %xmm5
    mulsd LQTR(%rip), %xmm5
    addsd %xmm5, %xmm3
    movsd %xmm3, 416(%rsp)       # b2 raw
    # b3 (raw)
    movsd 56(%rdx), %xmm0
    addsd 56(%rdx), %xmm0        # 2*s3
    movsd (%rdx), %xmm1          # s2
    subsd %xmm0, %xmm1
    addsd 112(%rdx), %xmm1       # t = s2-2*s3+s4
    movsd (%rdx), %xmm2          # s2
    mulsd LC3(%rip), %xmm2       # 3*s2
    movapd %xmm0, %xmm3
    addsd %xmm0, %xmm3           # 4*s3
    subsd %xmm3, %xmm2
    addsd 112(%rdx), %xmm2       # u = 3*s2-4*s3+s4
    movapd %xmm1, %xmm4
    mulsd %xmm1, %xmm4
    mulsd 536(%rsp), %xmm4
    movapd %xmm2, %xmm5
    mulsd %xmm2, %xmm5
    mulsd LQTR(%rip), %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, 424(%rsp)       # b3 raw
    # tau = |b1-b3| ; weighted b's
    movsd 408(%rsp), %xmm0
    subsd 424(%rsp), %xmm0
    andpd LABS(%rip), %xmm0      # tau
    movsd 408(%rsp), %xmm1
    addsd L1E36(%rip), %xmm1
    movapd %xmm0, %xmm2
    divsd %xmm1, %xmm2
    addsd L1(%rip), %xmm2
    movsd %xmm2, 408(%rsp)       # b1
    movsd 416(%rsp), %xmm1
    addsd L1E36(%rip), %xmm1
    movapd %xmm0, %xmm3
    divsd %xmm1, %xmm3
    addsd L1(%rip), %xmm3
    movsd %xmm3, 416(%rsp)       # b2
    movsd 424(%rsp), %xmm1
    addsd L1E36(%rip), %xmm1
    movapd %xmm0, %xmm4
    divsd %xmm1, %xmm4
    addsd L1(%rip), %xmm4
    movsd %xmm4, 424(%rsp)       # b3
    # q+ (up)
    movsd 408(%rsp), %xmm0
    mulsd L01(%rip), %xmm0       # a1 = 0.1*b1
    movsd 416(%rsp), %xmm1
    mulsd L06(%rip), %xmm1       # a2 = 0.6*b2
    movsd 424(%rsp), %xmm2
    mulsd L03(%rip), %xmm2       # a3 = 0.3*b3
    movapd %xmm0, %xmm5
    addsd %xmm1, %xmm5
    addsd %xmm2, %xmm5
    movsd L1(%rip), %xmm3
    divsd %xmm5, %xmm3           # inv = 1/(a1+a2+a3)
    mulsd %xmm3, %xmm0           # inv*a1
    movsd -112(%rdx), %xmm4
    mulsd 496(%rsp), %xmm4       #  2/6*s0
    movsd -56(%rdx), %xmm5
    mulsd 504(%rsp), %xmm5       # -7/6*s1
    addsd %xmm5, %xmm4
    movsd (%rdx), %xmm5
    mulsd 512(%rsp), %xmm5       # 11/6*s2
    addsd %xmm5, %xmm4
    mulsd %xmm4, %xmm0           # term1
    movsd -56(%rdx), %xmm5
    mulsd 520(%rsp), %xmm5       # -1/6*s1
    movsd (%rdx), %xmm4
    mulsd 528(%rsp), %xmm4       #  5/6*s2
    addsd %xmm4, %xmm5
    movsd 56(%rdx), %xmm4
    mulsd 496(%rsp), %xmm4       #  2/6*s3
    addsd %xmm4, %xmm5
    mulsd %xmm3, %xmm1           # inv*a2
    mulsd %xmm5, %xmm1           # term2
    addsd %xmm1, %xmm0
    movsd (%rdx), %xmm5
    mulsd 496(%rsp), %xmm5       #  2/6*s2
    movsd 56(%rdx), %xmm4
    mulsd 528(%rsp), %xmm4       #  5/6*s3
    addsd %xmm4, %xmm5
    movsd 112(%rdx), %xmm4
    mulsd 520(%rsp), %xmm4       # -1/6*s4
    addsd %xmm4, %xmm5
    mulsd %xmm3, %xmm2           # inv*a3
    mulsd %xmm5, %xmm2           # term3
    addsd %xmm2, %xmm0           # up raw
    mulsd 400(%rsp), %xmm0       # f*up
    movsd (%rdx), %xmm4          # s2
    mulsd 432(%rsp), %xmm4       # (1-f)*s2
    addsd %xmm4, %xmm0
    movsd %xmm0, 112(%rsp,%rcx,8)      # qp[v]
    # q- (um)
    movsd 408(%rsp), %xmm0
    mulsd L03(%rip), %xmm0       # a1 = 0.3*b1
    movsd 416(%rsp), %xmm1
    mulsd L06(%rip), %xmm1       # a2 = 0.6*b2
    movsd 424(%rsp), %xmm2
    mulsd L01(%rip), %xmm2       # a3 = 0.1*b3
    movapd %xmm0, %xmm5
    addsd %xmm1, %xmm5
    addsd %xmm2, %xmm5
    movsd L1(%rip), %xmm3
    divsd %xmm5, %xmm3           # inv
    mulsd %xmm3, %xmm0           # inv*a1
    movsd -112(%rdx), %xmm4
    mulsd 520(%rsp), %xmm4       # -1/6*s0
    movsd -56(%rdx), %xmm5
    mulsd 528(%rsp), %xmm5       #  5/6*s1
    addsd %xmm5, %xmm4
    movsd (%rdx), %xmm5
    mulsd 496(%rsp), %xmm5       #  2/6*s2
    addsd %xmm5, %xmm4
    mulsd %xmm4, %xmm0           # term1
    movsd -56(%rdx), %xmm5
    mulsd 496(%rsp), %xmm5       #  2/6*s1
    movsd (%rdx), %xmm4
    mulsd 528(%rsp), %xmm4       #  5/6*s2
    addsd %xmm4, %xmm5
    movsd 56(%rdx), %xmm4
    mulsd 520(%rsp), %xmm4       # -1/6*s3
    addsd %xmm4, %xmm5
    mulsd %xmm3, %xmm1           # inv*a2
    mulsd %xmm5, %xmm1           # term2
    addsd %xmm1, %xmm0
    movsd (%rdx), %xmm5
    mulsd 512(%rsp), %xmm5       # 11/6*s2
    movsd 56(%rdx), %xmm4
    mulsd 504(%rsp), %xmm4       # -7/6*s3
    addsd %xmm4, %xmm5
    movsd 112(%rdx), %xmm4
    mulsd 496(%rsp), %xmm4       #  2/6*s4
    addsd %xmm4, %xmm5
    mulsd %xmm3, %xmm2           # inv*a3
    mulsd %xmm5, %xmm2           # term3
    addsd %xmm2, %xmm0           # um raw
    mulsd 400(%rsp), %xmm0       # f*um
    movsd (%rdx), %xmm4          # s2
    mulsd 432(%rsp), %xmm4       # (1-f)*s2
    addsd %xmm4, %xmm0
    movsd %xmm0, 56(%rsp,%rcx,8)       # qm[v]
    # limited reconstruction: if (up-s2)*(s2-um) <= 0 -> both = s2
    movsd 112(%rsp,%rcx,8), %xmm1
    subsd (%rdx), %xmm1          # up - s2
    movsd (%rdx), %xmm2          # s2
    subsd 56(%rsp,%rcx,8), %xmm2 # s2 - um
    mulsd %xmm2, %xmm1
    xorps %xmm2, %xmm2
    comisd %xmm2, %xmm1
    ja 1f
    movsd (%rdx), %xmm0
    movsd %xmm0, 112(%rsp,%rcx,8)
    movsd %xmm0, 56(%rsp,%rcx,8)
1:  inc  %rcx
    cmp  $7, %rcx
    jne  .Lrec
    # floors
    movsd 112(%rsp), %xmm0       # qp[DENS]
    comisd 376(%rsp), %xmm0
    jae 1f
    movsd 376(%rsp), %xmm1
    movsd %xmm1, 112(%rsp)
1:  movsd 144(%rsp), %xmm0       # qp[PRES]
    comisd 384(%rsp), %xmm0
    jae 1f
    movsd 384(%rsp), %xmm1
    movsd %xmm1, 144(%rsp)
1:  movsd 56(%rsp), %xmm0        # qm[DENS]
    comisd 376(%rsp), %xmm0
    jae 1f
    movsd 376(%rsp), %xmm1
    movsd %xmm1, 56(%rsp)
1:  movsd 88(%rsp), %xmm0        # qm[PRES]
    comisd 384(%rsp), %xmm0
    jae 1f
    movsd 384(%rsp), %xmm1
    movsd %xmm1, 88(%rsp)
1:
    # for c < 0 there is no Riemann solve
    test %rbp, %rbp
    js   .Lcopy

    # ---------------- riemann(prevp, qm, hll, tiny, F) ----------------
    mov  %rbp, %rdi
    shl  $3, %rdi                # 8c
    imul $5, %rdi                # 40c
    add  %r15, %rdi              # flux + 40c
    mov  (%r13,%rbp,8), %rsi     # shock[c]
    or   8(%r13,%rbp,8), %rsi    # shock[c+1]
    and  %r14, %rsi              # hll flag
    # tiny rejection check on rL, pL, rR, pR
    movsd (%rsp), %xmm0
    comisd 368(%rsp), %xmm0
    jae 1f
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lrej
1:  movsd 32(%rsp), %xmm0
    comisd 368(%rsp), %xmm0
    jae 1f
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lrej
1:  movsd 56(%rsp), %xmm0
    comisd 368(%rsp), %xmm0
    jae 1f
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lrej
1:  movsd 88(%rsp), %xmm0
    comisd 368(%rsp), %xmm0
    jae 1f
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lrej
1:
    # sound speeds cL, cR
    movsd (%rsp), %xmm0          # rL
    movsd 32(%rsp), %xmm1        # pL
    mulsd 40(%rsp), %xmm1        # *gammaL
    divsd %xmm0, %xmm1
    sqrtsd %xmm1, %xmm1          # cL
    movsd 56(%rsp), %xmm2        # rR
    movsd 88(%rsp), %xmm3        # pR
    mulsd 96(%rsp), %xmm3        # *gammaR
    divsd %xmm2, %xmm3
    sqrtsd %xmm3, %xmm3          # cR
    # SL, SR
    movsd 8(%rsp), %xmm4
    subsd %xmm1, %xmm4           # uL-cL
    movsd 64(%rsp), %xmm5
    subsd %xmm3, %xmm5           # uR-cR
    minsd %xmm5, %xmm4
    movsd %xmm4, 440(%rsp)       # SL
    movsd 8(%rsp), %xmm0
    addsd %xmm1, %xmm0           # uL+cL
    movsd 64(%rsp), %xmm5
    addsd %xmm3, %xmm5           # uR+cR
    maxsd %xmm5, %xmm0
    movsd %xmm0, 448(%rsp)       # SR
    # UL and FL (L state = prevp)
    movsd (%rsp), %xmm1          # rL
    movsd %xmm1, 168(%rsp)       # UL[0]
    movsd 8(%rsp), %xmm2         # uL
    movapd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, 176(%rsp)       # UL[1] = rL*uL
    movsd 16(%rsp), %xmm4        # vL
    mulsd %xmm1, %xmm4
    movsd %xmm4, 184(%rsp)       # UL[2]
    movsd 24(%rsp), %xmm5        # wL
    mulsd %xmm1, %xmm5
    movsd %xmm5, 192(%rsp)       # UL[3]
    mulsd %xmm2, %xmm2           # uL^2
    movsd 16(%rsp), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm2
    movsd 24(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm2           # u2L
    mulsd LHALF(%rip), %xmm1     # 0.5*rL
    mulsd %xmm2, %xmm1
    addsd 48(%rsp), %xmm1
    movsd %xmm1, 200(%rsp)       # UL[4]
    movsd 176(%rsp), %xmm1
    movsd %xmm1, 248(%rsp)       # FL[0]
    mulsd 8(%rsp), %xmm1
    addsd 32(%rsp), %xmm1
    movsd %xmm1, 256(%rsp)       # FL[1]
    movsd 248(%rsp), %xmm1
    mulsd 16(%rsp), %xmm1
    movsd %xmm1, 264(%rsp)       # FL[2]
    movsd 248(%rsp), %xmm1
    mulsd 24(%rsp), %xmm1
    movsd %xmm1, 272(%rsp)       # FL[3]
    movsd 200(%rsp), %xmm1
    addsd 32(%rsp), %xmm1
    mulsd 8(%rsp), %xmm1
    movsd %xmm1, 280(%rsp)       # FL[4]
    # UR and FR (R state = qm)
    movsd 56(%rsp), %xmm1        # rR
    movsd %xmm1, 208(%rsp)       # UR[0]
    movsd 64(%rsp), %xmm2        # uR
    movapd %xmm2, %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, 216(%rsp)       # UR[1]
    movsd 72(%rsp), %xmm4        # vR
    mulsd %xmm1, %xmm4
    movsd %xmm4, 224(%rsp)       # UR[2]
    movsd 80(%rsp), %xmm5        # wR
    mulsd %xmm1, %xmm5
    movsd %xmm5, 232(%rsp)       # UR[3]
    mulsd %xmm2, %xmm2           # uR^2
    movsd 72(%rsp), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm2
    movsd 80(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    addsd %xmm5, %xmm2           # u2R
    mulsd LHALF(%rip), %xmm1     # 0.5*rR
    mulsd %xmm2, %xmm1
    addsd 104(%rsp), %xmm1
    movsd %xmm1, 240(%rsp)       # UR[4]
    movsd 216(%rsp), %xmm1
    movsd %xmm1, 288(%rsp)       # FR[0]
    mulsd 64(%rsp), %xmm1
    addsd 88(%rsp), %xmm1
    movsd %xmm1, 296(%rsp)       # FR[1]
    movsd 288(%rsp), %xmm1
    mulsd 72(%rsp), %xmm1
    movsd %xmm1, 304(%rsp)       # FR[2]
    movsd 288(%rsp), %xmm1
    mulsd 80(%rsp), %xmm1
    movsd %xmm1, 312(%rsp)       # FR[3]
    movsd 240(%rsp), %xmm1
    addsd 88(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    movsd %xmm1, 320(%rsp)       # FR[4]
    # choose HLL or HLLC
    test %rsi, %rsi
    jz   .Lhllc
    # ---- HLL ----
    movsd 440(%rsp), %xmm0       # SL
    xorps %xmm1, %xmm1
    comisd %xmm0, %xmm1          # 0 vs SL
    jb   .LhllL                  # SL > 0 -> FL
    movsd 448(%rsp), %xmm0       # SR
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0          # SR vs 0
    jb   .LhllR                  # SR < 0 -> FR
    xor  %ecx, %ecx              # average state
.Lhllavg:
    movsd 248(%rsp,%rcx,8), %xmm0    # FL[v]
    mulsd 448(%rsp), %xmm0           # SR*FL
    movsd 288(%rsp,%rcx,8), %xmm1    # FR[v]
    mulsd 440(%rsp), %xmm1           # SL*FR
    subsd %xmm1, %xmm0
    movsd 208(%rsp,%rcx,8), %xmm1    # UR[v]
    subsd 168(%rsp,%rcx,8), %xmm1    # UR-UL
    movsd 448(%rsp), %xmm2
    mulsd 440(%rsp), %xmm2           # SR*SL
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd 448(%rsp), %xmm3
    subsd 440(%rsp), %xmm3           # SR-SL
    divsd %xmm3, %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    inc  %rcx
    cmp  $5, %rcx
    jne  .Lhllavg
    jmp  .Lvisc
.LhllL:
    movsd 248(%rsp), %xmm0
    movsd %xmm0, (%rdi)
    movsd 256(%rsp), %xmm0
    movsd %xmm0, 8(%rdi)
    movsd 264(%rsp), %xmm0
    movsd %xmm0, 16(%rdi)
    movsd 272(%rsp), %xmm0
    movsd %xmm0, 24(%rdi)
    movsd 280(%rsp), %xmm0
    movsd %xmm0, 32(%rdi)
    jmp  .Lvisc
.LhllR:
    movsd 288(%rsp), %xmm0
    movsd %xmm0, (%rdi)
    movsd 296(%rsp), %xmm0
    movsd %xmm0, 8(%rdi)
    movsd 304(%rsp), %xmm0
    movsd %xmm0, 16(%rdi)
    movsd 312(%rsp), %xmm0
    movsd %xmm0, 24(%rdi)
    movsd 320(%rsp), %xmm0
    movsd %xmm0, 32(%rdi)
    jmp  .Lvisc
.Lhllc:
    # ---- HLLC ----
    movsd 440(%rsp), %xmm0       # SL
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae  .LhllL                  # SL >= 0 -> FL
    movsd 440(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    movsd %xmm0, 456(%rsp)       # nL = SL-uL
    movsd 448(%rsp), %xmm0
    subsd 64(%rsp), %xmm0
    movsd %xmm0, 464(%rsp)       # nR = SR-uR
    # qs = (rR*uR*nR - rL*uL*nL + pL - pR) / (rR*nR - rL*nL)
    movsd 56(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1        # rR*uR
    movsd 464(%rsp), %xmm2       # nR
    movapd %xmm1, %xmm3
    mulsd %xmm2, %xmm3           # rR*uR*nR
    movsd 56(%rsp), %xmm7
    mulsd %xmm2, %xmm7           # rR*nR   (denominator term)
    movsd (%rsp), %xmm4          # rL
    mulsd 8(%rsp), %xmm4         # rL*uL
    movsd 456(%rsp), %xmm5       # nL
    movsd (%rsp), %xmm0
    mulsd %xmm5, %xmm0           # rL*nL   (denominator term)
    movapd %xmm4, %xmm6
    mulsd %xmm5, %xmm6           # rL*uL*nL
    subsd %xmm6, %xmm3           # rR*uR*nR - rL*uL*nL
    movsd 32(%rsp), %xmm4
    subsd 88(%rsp), %xmm4        # pL-pR
    addsd %xmm4, %xmm3
    subsd %xmm0, %xmm7           # rR*nR - rL*nL
    divsd %xmm7, %xmm3
    movsd %xmm3, 472(%rsp)       # qs
    # ps = rL*nL*(qs-uL) + pL
    movsd (%rsp), %xmm0
    mulsd 456(%rsp), %xmm0       # rL*nL
    movsd 472(%rsp), %xmm1
    subsd 8(%rsp), %xmm1         # qs-uL
    mulsd %xmm1, %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 480(%rsp)       # ps
    # pick star state side
    movsd 472(%rsp), %xmm0       # qs
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae  .LusL                   # qs >= 0
    movsd 448(%rsp), %xmm0       # SR
    xorps %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae  .LusR                   # SR >= 0
    jmp  .LhllR                  # FR
.LusL:
    lea  168(%rsp), %r8          # U = UL
    lea  248(%rsp), %r9          # FF = FL
    movsd 440(%rsp), %xmm3       # S = SL
    movsd 456(%rsp), %xmm5       # n = nL
    movsd 32(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 488(%rsp)       # pL*uL
    jmp  .Lus
.LusR:
    lea  208(%rsp), %r8          # U = UR
    lea  288(%rsp), %r9          # FF = FR
    movsd 448(%rsp), %xmm3       # S = SR
    movsd 464(%rsp), %xmm5       # n = nR
    movsd 88(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 488(%rsp)       # pR*uR
.Lus:
    movapd %xmm3, %xmm4
    subsd 472(%rsp), %xmm4       # d = S - qs
    movsd (%r8), %xmm0           # U[0]
    mulsd %xmm5, %xmm0
    divsd %xmm4, %xmm0
    movsd %xmm0, 328(%rsp)       # US[0]
    mulsd 472(%rsp), %xmm0       # US[0]*qs
    movsd %xmm0, 336(%rsp)       # US[1]
    movsd 16(%r8), %xmm0
    mulsd %xmm5, %xmm0
    divsd %xmm4, %xmm0
    movsd %xmm0, 344(%rsp)       # US[2]
    movsd 24(%r8), %xmm0
    mulsd %xmm5, %xmm0
    divsd %xmm4, %xmm0
    movsd %xmm0, 352(%rsp)       # US[3]
    movsd 32(%r8), %xmm0
    mulsd %xmm5, %xmm0
    divsd %xmm4, %xmm0
    movsd 480(%rsp), %xmm1       # ps
    mulsd 472(%rsp), %xmm1       # ps*qs
    subsd 488(%rsp), %xmm1       # ps*qs - p*u
    divsd %xmm4, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 360(%rsp)       # US[4]
    xor  %esi, %esi              # byte offset
.LhllcF:
    movsd 328(%rsp,%rsi), %xmm0  # US[v]
    subsd (%r8,%rsi), %xmm0      # US[v]-U[v]
    mulsd %xmm3, %xmm0           # *S
    addsd (%r9,%rsi), %xmm0      # +FF[v]
    movsd %xmm0, (%rdi,%rsi)
    add  $8, %rsi
    cmp  $40, %rsi
    jne  .LhllcF
    jmp  .Lvisc
.Lrej:
    xorps %xmm0, %xmm0
    movsd %xmm0, (%rdi)
    movsd %xmm0, 8(%rdi)
    movsd %xmm0, 16(%rdi)
    movsd %xmm0, 24(%rdi)
    movsd %xmm0, 32(%rdi)
    # fall through to viscosity

    # ---------------- artificial viscosity ----------------
.Lvisc:
    lea  -56(%rax), %rsi         # a = &Q(c-1,0)  (b = rax = &Q(c,0))
    movsd 8(%rax), %xmm2         # b.u
    subsd 8(%rsi), %xmm2         # b.u - a.u
    xorps %xmm1, %xmm1
    subsd %xmm2, %xmm1           # d = -(b.u-a.u)
    xorps %xmm2, %xmm2
    maxsd %xmm2, %xmm1           # max(d,0)
    mulsd 392(%rsp), %xmm1       # avisc
    # eb = b.d*0.5*b.u2 + b.rhoe
    movsd 8(%rax), %xmm2
    mulsd %xmm2, %xmm2
    movsd 16(%rax), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2
    movsd 24(%rax), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm2           # b.u2
    movsd (%rax), %xmm3          # b.d
    mulsd LHALF(%rip), %xmm3
    mulsd %xmm2, %xmm3
    addsd 48(%rax), %xmm3        # eb
    # ea = a.d*0.5*a.u2 + a.rhoe
    movsd 8(%rsi), %xmm2
    mulsd %xmm2, %xmm2
    movsd 16(%rsi), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm2
    movsd 24(%rsi), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm4, %xmm2           # a.u2
    movsd (%rsi), %xmm4          # a.d
    mulsd LHALF(%rip), %xmm4
    mulsd %xmm2, %xmm4
    addsd 48(%rsi), %xmm4        # ea
    # F[0] += avisc*(a.d - b.d)
    movsd (%rdi), %xmm0
    movsd (%rsi), %xmm2
    subsd (%rax), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    movsd %xmm0, (%rdi)
    # F[1] += avisc*(a.d*a.u - b.d*b.u)
    movsd (%rsi), %xmm0
    mulsd 8(%rsi), %xmm0
    movsd (%rax), %xmm2
    mulsd 8(%rax), %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    addsd 8(%rdi), %xmm0
    movsd %xmm0, 8(%rdi)
    # F[2] += avisc*(a.d*a.v - b.d*b.v)
    movsd (%rsi), %xmm0
    mulsd 16(%rsi), %xmm0
    movsd (%rax), %xmm2
    mulsd 16(%rax), %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    addsd 16(%rdi), %xmm0
    movsd %xmm0, 16(%rdi)
    # F[3] += avisc*(a.d*a.w - b.d*b.w)
    movsd (%rsi), %xmm0
    mulsd 24(%rsi), %xmm0
    movsd (%rax), %xmm2
    mulsd 24(%rax), %xmm2
    subsd %xmm2, %xmm0
    mulsd %xmm1, %xmm0
    addsd 24(%rdi), %xmm0
    movsd %xmm0, 24(%rdi)
    # F[4] += avisc*(ea - eb)
    movsd %xmm4, %xmm0
    subsd %xmm3, %xmm0
    mulsd %xmm1, %xmm0
    addsd 32(%rdi), %xmm0
    movsd %xmm0, 32(%rdi)

    # ---------------- prevp = qp ----------------
.Lcopy:
    movsd 112(%rsp), %xmm0
    movsd %xmm0, (%rsp)
    movsd 120(%rsp), %xmm0
    movsd %xmm0, 8(%rsp)
    movsd 128(%rsp), %xmm0
    movsd %xmm0, 16(%rsp)
    movsd 136(%rsp), %xmm0
    movsd %xmm0, 24(%rsp)
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 32(%rsp)
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 40(%rsp)
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 48(%rsp)
    inc  %rbp
    cmp  %rbx, %rbp
    jle  .Lloop

    add  $552, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .align 16
LABS:   .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
    .align 8
LC2:    .double 2.0
LC3:    .double 3.0
LC5:    .double 5.0
LC6:    .double 6.0
LC11:   .double 11.0
LC12:   .double 12.0
LC13:   .double 13.0
LCm1:   .double -1.0
LCm7:   .double -7.0
L01:    .double 0.1
L03:    .double 0.3
L06:    .double 0.6
L1:     .double 1.0
LHALF:  .double 0.5
LQTR:   .double 0.25
L075:   .double 0.75
L085:   .double 0.85
L1E36:  .double 1e-36
L1E99:  .double 1e-99
