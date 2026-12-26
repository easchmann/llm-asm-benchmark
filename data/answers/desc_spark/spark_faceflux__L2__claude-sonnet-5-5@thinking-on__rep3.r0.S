    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

# ---------------------------------------------------------------
# ftilde: rdi = pointer to cell j (7 doubles); returns xmm0 = f~_j
# clobbers xmm0-xmm3
# ---------------------------------------------------------------
ftilde:
    vmovsd   88(%rdi),%xmm0
    vsubsd   -24(%rdi),%xmm0,%xmm0
    vandpd   KABS(%rip),%xmm0,%xmm0
    vmovsd   144(%rdi),%xmm1
    vsubsd   -80(%rdi),%xmm1,%xmm1
    vandpd   KABS(%rip),%xmm1,%xmm1
    vmaxsd   KETA(%rip),%xmm1,%xmm1
    vdivsd   %xmm1,%xmm0,%xmm1
    vmovsd   K085(%rip),%xmm2
    vsubsd   %xmm1,%xmm2,%xmm2
    vmovsd   K085(%rip),%xmm3
    vsubsd   K075(%rip),%xmm3,%xmm3
    vdivsd   %xmm3,%xmm2,%xmm2
    vminsd   K1(%rip),%xmm2,%xmm2
    vxorpd   %xmm3,%xmm3,%xmm3
    vmaxsd   %xmm3,%xmm2,%xmm2
    vmovsd   40(%rdi),%xmm3
    vmulsd   32(%rdi),%xmm3,%xmm3
    vdivsd   %xmm3,%xmm0,%xmm0
    vmovsd   K075(%rip),%xmm1
    vsubsd   %xmm0,%xmm1,%xmm1
    vmovsd   K075(%rip),%xmm3
    vsubsd   K025(%rip),%xmm3,%xmm3
    vdivsd   %xmm3,%xmm1,%xmm1
    vminsd   K1(%rip),%xmm1,%xmm1
    vmaxsd   %xmm2,%xmm1,%xmm1
    vmovsd   64(%rdi),%xmm3
    vucomisd -48(%rdi),%xmm3
    jb       .Lft_ok
    vmovsd   K1(%rip),%xmm1
.Lft_ok:
    vmovapd  %xmm1,%xmm0
    ret

# ---------------------------------------------------------------
# flat: rdi = cell C pointer; returns xmm15 = f_C ; rdi preserved
# ---------------------------------------------------------------
flat:
    sub      $56,%rdi
    call     ftilde
    vmovapd  %xmm0,%xmm15
    add      $56,%rdi
    call     ftilde
    vminsd   %xmm0,%xmm15,%xmm15
    add      $56,%rdi
    call     ftilde
    vminsd   %xmm0,%xmm15,%xmm15
    sub      $56,%rdi
    ret

# ---------------------------------------------------------------
# weno: rdi = pointer to variable in cell C (stride 56 bytes), xmm15 = f_C
# returns xmm0 = q+, xmm1 = q-
# ---------------------------------------------------------------
weno:
    vmovsd   -112(%rdi),%xmm0
    vmovsd   -56(%rdi),%xmm1
    vmovsd   0(%rdi),%xmm2
    vmovsd   56(%rdi),%xmm3
    vmovsd   112(%rdi),%xmm4
    # beta1
    vaddsd   %xmm1,%xmm1,%xmm6
    vsubsd   %xmm6,%xmm0,%xmm5
    vaddsd   %xmm2,%xmm5,%xmm5
    vmulsd   %xmm5,%xmm5,%xmm5
    vmulsd   KTT(%rip),%xmm5,%xmm5
    vmulsd   K4(%rip),%xmm1,%xmm6
    vsubsd   %xmm6,%xmm0,%xmm6
    vmulsd   K3(%rip),%xmm2,%xmm7
    vaddsd   %xmm7,%xmm6,%xmm6
    vmulsd   %xmm6,%xmm6,%xmm6
    vmulsd   KQ(%rip),%xmm6,%xmm6
    vaddsd   %xmm6,%xmm5,%xmm5
    # beta2
    vaddsd   %xmm2,%xmm2,%xmm7
    vsubsd   %xmm7,%xmm1,%xmm6
    vaddsd   %xmm3,%xmm6,%xmm6
    vmulsd   %xmm6,%xmm6,%xmm6
    vmulsd   KTT(%rip),%xmm6,%xmm6
    vsubsd   %xmm3,%xmm1,%xmm7
    vmulsd   %xmm7,%xmm7,%xmm7
    vmulsd   KQ(%rip),%xmm7,%xmm7
    vaddsd   %xmm7,%xmm6,%xmm6
    # beta3
    vaddsd   %xmm3,%xmm3,%xmm8
    vsubsd   %xmm8,%xmm2,%xmm7
    vaddsd   %xmm4,%xmm7,%xmm7
    vmulsd   %xmm7,%xmm7,%xmm7
    vmulsd   KTT(%rip),%xmm7,%xmm7
    vmulsd   K3(%rip),%xmm2,%xmm8
    vmulsd   K4(%rip),%xmm3,%xmm9
    vsubsd   %xmm9,%xmm8,%xmm8
    vaddsd   %xmm4,%xmm8,%xmm8
    vmulsd   %xmm8,%xmm8,%xmm8
    vmulsd   KQ(%rip),%xmm8,%xmm8
    vaddsd   %xmm8,%xmm7,%xmm7
    # tau5
    vsubsd   %xmm7,%xmm5,%xmm8
    vandpd   KABS(%rip),%xmm8,%xmm8
    # r_k = 1 + tau/(beta_k+eps)
    vaddsd   KEPS(%rip),%xmm5,%xmm5
    vdivsd   %xmm5,%xmm8,%xmm5
    vaddsd   K1(%rip),%xmm5,%xmm5
    vaddsd   KEPS(%rip),%xmm6,%xmm6
    vdivsd   %xmm6,%xmm8,%xmm6
    vaddsd   K1(%rip),%xmm6,%xmm6
    vaddsd   KEPS(%rip),%xmm7,%xmm7
    vdivsd   %xmm7,%xmm8,%xmm7
    vaddsd   K1(%rip),%xmm7,%xmm7
    # P1 (xmm8)
    vmulsd   KT(%rip),%xmm0,%xmm8
    vmulsd   KSS(%rip),%xmm1,%xmm14
    vsubsd   %xmm14,%xmm8,%xmm8
    vmulsd   KES(%rip),%xmm2,%xmm14
    vaddsd   %xmm14,%xmm8,%xmm8
    # P2 (xmm9)
    vmulsd   KFS(%rip),%xmm2,%xmm9
    vmulsd   KS(%rip),%xmm1,%xmm14
    vsubsd   %xmm14,%xmm9,%xmm9
    vmulsd   KT(%rip),%xmm3,%xmm14
    vaddsd   %xmm14,%xmm9,%xmm9
    # P3 (xmm10)
    vmulsd   KT(%rip),%xmm2,%xmm10
    vmulsd   KFS(%rip),%xmm3,%xmm14
    vaddsd   %xmm14,%xmm10,%xmm10
    vmulsd   KS(%rip),%xmm4,%xmm14
    vsubsd   %xmm14,%xmm10,%xmm10
    # M1 (xmm11)
    vmulsd   KFS(%rip),%xmm1,%xmm11
    vmulsd   KS(%rip),%xmm0,%xmm14
    vsubsd   %xmm14,%xmm11,%xmm11
    vmulsd   KT(%rip),%xmm2,%xmm14
    vaddsd   %xmm14,%xmm11,%xmm11
    # M2 (xmm12)
    vmulsd   KT(%rip),%xmm1,%xmm12
    vmulsd   KFS(%rip),%xmm2,%xmm14
    vaddsd   %xmm14,%xmm12,%xmm12
    vmulsd   KS(%rip),%xmm3,%xmm14
    vsubsd   %xmm14,%xmm12,%xmm12
    # M3 (xmm13)
    vmulsd   KES(%rip),%xmm2,%xmm13
    vmulsd   KSS(%rip),%xmm3,%xmm14
    vsubsd   %xmm14,%xmm13,%xmm13
    vmulsd   KT(%rip),%xmm4,%xmm14
    vaddsd   %xmm14,%xmm13,%xmm13
    # plus weights
    vmulsd   KG1(%rip),%xmm5,%xmm0
    vmulsd   KG2(%rip),%xmm6,%xmm1
    vmulsd   KG3(%rip),%xmm7,%xmm3
    vaddsd   %xmm1,%xmm0,%xmm4
    vaddsd   %xmm3,%xmm4,%xmm4
    vdivsd   %xmm4,%xmm0,%xmm0
    vdivsd   %xmm4,%xmm1,%xmm1
    vdivsd   %xmm4,%xmm3,%xmm3
    vmulsd   %xmm8,%xmm0,%xmm0
    vmulsd   %xmm9,%xmm1,%xmm1
    vmulsd   %xmm10,%xmm3,%xmm3
    vaddsd   %xmm1,%xmm0,%xmm0
    vaddsd   %xmm3,%xmm0,%xmm0
    # minus weights
    vmulsd   KG3(%rip),%xmm5,%xmm1
    vmulsd   KG2(%rip),%xmm6,%xmm3
    vmulsd   KG1(%rip),%xmm7,%xmm4
    vaddsd   %xmm3,%xmm1,%xmm5
    vaddsd   %xmm4,%xmm5,%xmm5
    vdivsd   %xmm5,%xmm1,%xmm1
    vdivsd   %xmm5,%xmm3,%xmm3
    vdivsd   %xmm5,%xmm4,%xmm4
    vmulsd   %xmm11,%xmm1,%xmm1
    vmulsd   %xmm12,%xmm3,%xmm3
    vmulsd   %xmm13,%xmm4,%xmm4
    vaddsd   %xmm3,%xmm1,%xmm1
    vaddsd   %xmm4,%xmm1,%xmm1
    # blend with flattening
    vmovsd   K1(%rip),%xmm14
    vsubsd   %xmm15,%xmm14,%xmm14
    vmulsd   %xmm14,%xmm2,%xmm3
    vmulsd   %xmm15,%xmm0,%xmm0
    vaddsd   %xmm3,%xmm0,%xmm0
    vmulsd   %xmm15,%xmm1,%xmm1
    vaddsd   %xmm3,%xmm1,%xmm1
    # monotonicity check
    vsubsd   %xmm2,%xmm0,%xmm4
    vsubsd   %xmm1,%xmm2,%xmm5
    vmulsd   %xmm5,%xmm4,%xmm4
    vxorpd   %xmm6,%xmm6,%xmm6
    vucomisd %xmm6,%xmm4
    ja       .Lw_keep
    vmovapd  %xmm2,%xmm0
    vmovapd  %xmm2,%xmm1
.Lw_keep:
    ret

# ---------------------------------------------------------------
# side: rdi = state ptr (7 doubles), rsi = F out (5), rdx = U out (5)
# returns xmm0 = u, xmm1 = c
# ---------------------------------------------------------------
side:
    vmovsd   0(%rdi),%xmm0
    vmovsd   8(%rdi),%xmm1
    vmovsd   16(%rdi),%xmm2
    vmovsd   24(%rdi),%xmm3
    vmovsd   32(%rdi),%xmm4
    vmovsd   40(%rdi),%xmm5
    vmovsd   48(%rdi),%xmm6
    vmulsd   %xmm4,%xmm5,%xmm7
    vdivsd   %xmm0,%xmm7,%xmm7
    vsqrtsd  %xmm7,%xmm7,%xmm7
    vmulsd   %xmm1,%xmm1,%xmm8
    vmulsd   %xmm2,%xmm2,%xmm9
    vaddsd   %xmm9,%xmm8,%xmm8
    vmulsd   %xmm3,%xmm3,%xmm9
    vaddsd   %xmm9,%xmm8,%xmm8
    vmulsd   KHALF(%rip),%xmm0,%xmm9
    vmulsd   %xmm8,%xmm9,%xmm8
    vaddsd   %xmm6,%xmm8,%xmm8
    vmulsd   %xmm1,%xmm0,%xmm9
    vmulsd   %xmm2,%xmm0,%xmm10
    vmulsd   %xmm3,%xmm0,%xmm11
    vmovsd   %xmm0,0(%rdx)
    vmovsd   %xmm9,8(%rdx)
    vmovsd   %xmm10,16(%rdx)
    vmovsd   %xmm11,24(%rdx)
    vmovsd   %xmm8,32(%rdx)
    vmovsd   %xmm9,0(%rsi)
    vmulsd   %xmm1,%xmm9,%xmm12
    vaddsd   %xmm4,%xmm12,%xmm12
    vmovsd   %xmm12,8(%rsi)
    vmulsd   %xmm2,%xmm9,%xmm12
    vmovsd   %xmm12,16(%rsi)
    vmulsd   %xmm3,%xmm9,%xmm12
    vmovsd   %xmm12,24(%rsi)
    vaddsd   %xmm4,%xmm8,%xmm12
    vmulsd   %xmm1,%xmm12,%xmm12
    vmovsd   %xmm12,32(%rsi)
    vmovapd  %xmm1,%xmm0
    vmovapd  %xmm7,%xmm1
    ret

# ---------------------------------------------------------------
# wcell: rdi = cell ptr, rsi = out (5 doubles) : W vector
# ---------------------------------------------------------------
wcell:
    vmovsd   0(%rdi),%xmm0
    vmovsd   8(%rdi),%xmm1
    vmovsd   16(%rdi),%xmm2
    vmovsd   24(%rdi),%xmm3
    vmovsd   48(%rdi),%xmm6
    vmulsd   %xmm1,%xmm1,%xmm8
    vmulsd   %xmm2,%xmm2,%xmm9
    vaddsd   %xmm9,%xmm8,%xmm8
    vmulsd   %xmm3,%xmm3,%xmm9
    vaddsd   %xmm9,%xmm8,%xmm8
    vmulsd   KHALF(%rip),%xmm0,%xmm9
    vmulsd   %xmm8,%xmm9,%xmm8
    vaddsd   %xmm6,%xmm8,%xmm8
    vmovsd   %xmm0,0(%rsi)
    vmulsd   %xmm1,%xmm0,%xmm1
    vmovsd   %xmm1,8(%rsi)
    vmulsd   %xmm2,%xmm0,%xmm2
    vmovsd   %xmm2,16(%rsi)
    vmulsd   %xmm3,%xmm0,%xmm3
    vmovsd   %xmm3,24(%rsi)
    vmovsd   %xmm8,32(%rsi)
    ret

# ---------------------------------------------------------------
# starflux: rdi = state, rsi = F_s, rdx = U_s, rcx = out
# xmm0 = S, xmm1 = q*, xmm2 = p*
# out = F + S (U* - U)
# ---------------------------------------------------------------
starflux:
    vmovsd   0(%rdi),%xmm3
    vmovsd   8(%rdi),%xmm4
    vmovsd   16(%rdi),%xmm5
    vmovsd   24(%rdi),%xmm6
    vmovsd   32(%rdi),%xmm7
    vsubsd   %xmm4,%xmm0,%xmm8
    vsubsd   %xmm1,%xmm0,%xmm9
    vmulsd   %xmm8,%xmm3,%xmm10
    vdivsd   %xmm9,%xmm10,%xmm10
    vmulsd   %xmm1,%xmm10,%xmm11
    vmulsd   %xmm5,%xmm3,%xmm12
    vmulsd   %xmm8,%xmm12,%xmm12
    vdivsd   %xmm9,%xmm12,%xmm12
    vmulsd   %xmm6,%xmm3,%xmm13
    vmulsd   %xmm8,%xmm13,%xmm13
    vdivsd   %xmm9,%xmm13,%xmm13
    vmovsd   32(%rdx),%xmm14
    vmulsd   %xmm8,%xmm14,%xmm14
    vmulsd   %xmm1,%xmm2,%xmm15
    vaddsd   %xmm15,%xmm14,%xmm14
    vmulsd   %xmm4,%xmm7,%xmm4
    vsubsd   %xmm4,%xmm14,%xmm14
    vdivsd   %xmm9,%xmm14,%xmm14
    vsubsd   0(%rdx),%xmm10,%xmm10
    vmulsd   %xmm0,%xmm10,%xmm10
    vaddsd   0(%rsi),%xmm10,%xmm10
    vmovsd   %xmm10,0(%rcx)
    vsubsd   8(%rdx),%xmm11,%xmm11
    vmulsd   %xmm0,%xmm11,%xmm11
    vaddsd   8(%rsi),%xmm11,%xmm11
    vmovsd   %xmm11,8(%rcx)
    vsubsd   16(%rdx),%xmm12,%xmm12
    vmulsd   %xmm0,%xmm12,%xmm12
    vaddsd   16(%rsi),%xmm12,%xmm12
    vmovsd   %xmm12,16(%rcx)
    vsubsd   24(%rdx),%xmm13,%xmm13
    vmulsd   %xmm0,%xmm13,%xmm13
    vaddsd   24(%rsi),%xmm13,%xmm13
    vmovsd   %xmm13,24(%rcx)
    vsubsd   32(%rdx),%xmm14,%xmm14
    vmulsd   %xmm0,%xmm14,%xmm14
    vaddsd   32(%rsi),%xmm14,%xmm14
    vmovsd   %xmm14,32(%rcx)
    ret

    .macro HLLCOMP o
    vmovsd   (144+\o)(%rsp),%xmm0
    vmulsd   %xmm9,%xmm0,%xmm0
    vmovsd   (184+\o)(%rsp),%xmm1
    vmulsd   %xmm8,%xmm1,%xmm1
    vsubsd   %xmm1,%xmm0,%xmm0
    vmovsd   (264+\o)(%rsp),%xmm1
    vsubsd   (224+\o)(%rsp),%xmm1,%xmm1
    vmulsd   %xmm10,%xmm1,%xmm1
    vaddsd   %xmm1,%xmm0,%xmm0
    vdivsd   %xmm11,%xmm0,%xmm0
    vmovsd   %xmm0,\o(%r15)
    .endm

    .macro VISC o
    vmovsd   (352+\o)(%rsp),%xmm1
    vsubsd   (392+\o)(%rsp),%xmm1,%xmm1
    vmulsd   %xmm0,%xmm1,%xmm1
    vaddsd   \o(%r15),%xmm1,%xmm1
    vmovsd   %xmm1,\o(%r15)
    .endm

spark_faceflux:
    push     %rbx
    push     %rbp
    push     %r12
    push     %r13
    push     %r14
    push     %r15
    sub      $432,%rsp
    vmovsd   %xmm0,112(%rsp)
    vmovsd   %xmm1,120(%rsp)
    vmovsd   %xmm2,128(%rsp)
    vmovsd   %xmm3,136(%rsp)
    lea      1(%rdi),%r12
    lea      168(%rsi),%rbx
    mov      %rdx,%r14
    mov      %rcx,%rbp
    mov      %r8,%r15

.Lloop:
    # left state from cell A (plus)
    mov      %rbx,%rdi
    call     flat
    xor      %r13d,%r13d
.Lla:
    lea      (%rbx,%r13,8),%rdi
    call     weno
    vmovsd   %xmm0,(%rsp,%r13,8)
    inc      %r13
    cmp      $7,%r13
    jb       .Lla
    # right state from cell B (minus)
    lea      56(%rbx),%rdi
    call     flat
    xor      %r13d,%r13d
.Llb:
    lea      56(%rbx,%r13,8),%rdi
    call     weno
    vmovsd   %xmm1,56(%rsp,%r13,8)
    inc      %r13
    cmp      $7,%r13
    jb       .Llb

    # hybrid & H flag
    xor      %r10d,%r10d
    test     %rbp,%rbp
    jz       .Lnoh
    cmpq     $0,(%r14)
    jne      .Lseth
    cmpq     $0,8(%r14)
    je       .Lnoh
.Lseth:
    mov      $1,%r10d
.Lnoh:
    # floors
    vmovsd   0(%rsp),%xmm1
    vmaxsd   120(%rsp),%xmm1,%xmm1
    vmovsd   %xmm1,0(%rsp)
    vmovsd   32(%rsp),%xmm1
    vmaxsd   128(%rsp),%xmm1,%xmm1
    vmovsd   %xmm1,32(%rsp)
    vmovsd   56(%rsp),%xmm1
    vmaxsd   120(%rsp),%xmm1,%xmm1
    vmovsd   %xmm1,56(%rsp)
    vmovsd   88(%rsp),%xmm1
    vmaxsd   128(%rsp),%xmm1,%xmm1
    vmovsd   %xmm1,88(%rsp)
    # tiny check
    vmovsd   112(%rsp),%xmm0
    vucomisd 0(%rsp),%xmm0
    ja       .Lzero
    vucomisd 32(%rsp),%xmm0
    ja       .Lzero
    vucomisd 56(%rsp),%xmm0
    ja       .Lzero
    vucomisd 88(%rsp),%xmm0
    ja       .Lzero
    # sides
    lea      0(%rsp),%rdi
    lea      144(%rsp),%rsi
    lea      224(%rsp),%rdx
    call     side
    vsubsd   %xmm1,%xmm0,%xmm13
    vaddsd   %xmm1,%xmm0,%xmm14
    lea      56(%rsp),%rdi
    lea      184(%rsp),%rsi
    lea      264(%rsp),%rdx
    call     side
    vsubsd   %xmm1,%xmm0,%xmm2
    vaddsd   %xmm1,%xmm0,%xmm3
    vminsd   %xmm2,%xmm13,%xmm8
    vmaxsd   %xmm3,%xmm14,%xmm9
    test     %r10,%r10
    jnz      .Lhll

    # ---- HLLC ----
    vxorpd   %xmm7,%xmm7,%xmm7
    vucomisd %xmm7,%xmm8
    jae      .LcopyFL
    vmovsd   8(%rsp),%xmm0
    vmovsd   0(%rsp),%xmm1
    vmovsd   32(%rsp),%xmm2
    vmovsd   64(%rsp),%xmm3
    vmovsd   56(%rsp),%xmm4
    vmovsd   88(%rsp),%xmm5
    vsubsd   %xmm0,%xmm8,%xmm10
    vsubsd   %xmm3,%xmm9,%xmm11
    vmulsd   %xmm3,%xmm4,%xmm12
    vmulsd   %xmm11,%xmm12,%xmm12
    vmulsd   %xmm0,%xmm1,%xmm13
    vmulsd   %xmm10,%xmm13,%xmm13
    vsubsd   %xmm13,%xmm12,%xmm12
    vaddsd   %xmm2,%xmm12,%xmm12
    vsubsd   %xmm5,%xmm12,%xmm12
    vmulsd   %xmm11,%xmm4,%xmm13
    vmulsd   %xmm10,%xmm1,%xmm14
    vsubsd   %xmm14,%xmm13,%xmm13
    vdivsd   %xmm13,%xmm12,%xmm12
    vsubsd   %xmm0,%xmm12,%xmm13
    vmulsd   %xmm13,%xmm14,%xmm14
    vaddsd   %xmm2,%xmm14,%xmm14
    vxorpd   %xmm7,%xmm7,%xmm7
    vucomisd %xmm7,%xmm12
    jb       .Lright
    vmovapd  %xmm8,%xmm0
    vmovapd  %xmm12,%xmm1
    vmovapd  %xmm14,%xmm2
    lea      0(%rsp),%rdi
    lea      144(%rsp),%rsi
    lea      224(%rsp),%rdx
    mov      %r15,%rcx
    call     starflux
    jmp      .Lvisc
.Lright:
    vucomisd %xmm7,%xmm9
    jb       .LcopyFR
    vmovapd  %xmm9,%xmm0
    vmovapd  %xmm12,%xmm1
    vmovapd  %xmm14,%xmm2
    lea      56(%rsp),%rdi
    lea      184(%rsp),%rsi
    lea      264(%rsp),%rdx
    mov      %r15,%rcx
    call     starflux
    jmp      .Lvisc

    # ---- HLL (hybrid shock) ----
.Lhll:
    vxorpd   %xmm7,%xmm7,%xmm7
    vucomisd %xmm7,%xmm8
    ja       .LcopyFL
    vucomisd %xmm7,%xmm9
    jb       .LcopyFR
    vmulsd   %xmm9,%xmm8,%xmm10
    vsubsd   %xmm8,%xmm9,%xmm11
    HLLCOMP  0
    HLLCOMP  8
    HLLCOMP  16
    HLLCOMP  24
    HLLCOMP  32
    jmp      .Lvisc

.LcopyFL:
    vmovups  144(%rsp),%ymm0
    vmovups  %ymm0,(%r15)
    vmovsd   176(%rsp),%xmm0
    vmovsd   %xmm0,32(%r15)
    jmp      .Lvisc
.LcopyFR:
    vmovups  184(%rsp),%ymm0
    vmovups  %ymm0,(%r15)
    vmovsd   216(%rsp),%xmm0
    vmovsd   %xmm0,32(%r15)
    jmp      .Lvisc
.Lzero:
    vxorpd   %ymm0,%ymm0,%ymm0
    vmovups  %ymm0,(%r15)
    vmovsd   %xmm0,32(%r15)

.Lvisc:
    mov      %rbx,%rdi
    lea      352(%rsp),%rsi
    call     wcell
    lea      56(%rbx),%rdi
    lea      392(%rsp),%rsi
    call     wcell
    vmovsd   8(%rbx),%xmm0
    vsubsd   64(%rbx),%xmm0,%xmm0
    vxorpd   %xmm1,%xmm1,%xmm1
    vmaxsd   %xmm1,%xmm0,%xmm0
    vmulsd   136(%rsp),%xmm0,%xmm0
    VISC     0
    VISC     8
    VISC     16
    VISC     24
    VISC     32

    add      $56,%rbx
    add      $8,%r14
    add      $40,%r15
    dec      %r12
    jnz      .Lloop

    vzeroupper
    add      $432,%rsp
    pop      %r15
    pop      %r14
    pop      %r13
    pop      %r12
    pop      %rbp
    pop      %rbx
    ret
    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .balign 16
KABS:   .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
K1:     .double 1.0
K3:     .double 3.0
K4:     .double 4.0
KQ:     .double 0.25
KHALF:  .double 0.5
KT:     .quad 0x3FD5555555555555
KS:     .quad 0x3FC5555555555555
KFS:    .quad 0x3FEAAAAAAAAAAAAB
KSS:    .quad 0x3FF2AAAAAAAAAAAB
KES:    .quad 0x3FFD555555555555
KTT:    .quad 0x3FF1555555555555
KEPS:   .double 1e-36
KETA:   .double 1e-99
K085:   .double 0.85
K075:   .double 0.75
K025:   .double 0.25
KG1:    .double 0.1
KG2:    .double 0.6
KG3:    .double 0.3
    .section .note.GNU-stack,"",@progbits
