.text
.globl ni_faceflux
ni_faceflux:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $128, %rsp
    movq %rdi, -88(%rbp)        # n
    movq %rsi, -96(%rbp)        # q
    movq %rdx, -104(%rbp)       # shock
    movl %ecx, -108(%rbp)       # hybrid
    movsd %xmm0, -120(%rbp)     # tiny
    movsd %xmm1, -128(%rbp)     # smalldens
    movsd %xmm2, -136(%rbp)     # smallpres
    movsd %xmm3, -144(%rbp)     # cvisc
    movq %r8, -152(%rbp)        # flux
    
    # local storage: prevp[7], qm[7], qp[7] start at -224
    leaq -224(%rbp), %r12   # prevp
    leaq -200(%rbp), %r13   # qm
    leaq -176(%rbp), %r14   # qp
    
    movq $-1, %r15          # c = -1
    
.loop_c:
    # flattening(q, c)
    # compute i=c, need q pointers
    movq -96(%rbp), %rax
    leaq 21(%rax), %rdx     # Q(i-2){2} base = (i-2+3)*7 = 7i+7 => 21 for i=-1
    # actually we will use offsets directly
    
    # dpi: Q(i+1) - Q(i-1)
    # Q(i+1): offset 7*(i+1+3)*8 = 56i+224
    # Q(i-1): offset 56i+112
    # Q(i+2): offset 56i+280
    # Q(i-2): offset 56i+56
    
    # Since i=c varies, let's use derived offsets:
    # base = c*56 + 56 (because (c-2+3)=c+1 so 7*(c+1) = 7c+7 => 56c+56)
    # but we will compute directly.
    
    movq %r15, %rcx        # c
    imulq $56, %rcx, %rcx
    movq -96(%rbp), %rax
    # Q(i+1,PRES): offset 56*(i+1)+4*8 = 56c+56+32 = 56c+88
    # Q(i-1,PRES): 56c+56-32 = 56c+24
    movsd 88(%rax,%rcx), %xmm0
    subsd 24(%rax,%rcx), %xmm0
    movsd %xmm0, -16(%rbp)   # dp
    # dp = fabs(dp)
    movsd -16(%rbp), %xmm0
    andpd %xmm0, %xmm0
    subsd %xmm0, %xmm0
    # copy negative if needed (we'll just take absolute by checking sign)
    movsd %xmm0, -16(%rbp)
    # Actually do it properly:
    movsd 88(%rax,%rcx), %xmm1
    subsd 24(%rax,%rcx), %xmm1
    movapd %xmm1, %xmm2
    xorpd %xmm2, %xmm2
    cmpltsd %xmm2, %xmm1
    # if xmm1<0 then xmm1 = -xmm1
    movapd %xmm1, %xmm3
    movsd .Lnegzero(%rip), %xmm4
    xorps %xmm4, %xmm1
    # but still need branchless:
    movapd %xmm1, %xmm0
    movsd .Lzero(%rip), %xmm2
    cmpltsd %xmm0, %xmm2   # if 0 < dp (positive) skip
    # We'll just do if (dp<0) dp=-dp via conditional moves
    # Since doing it properly now: 
    movsd 88(%rax,%rcx), %xmm0
    subsd 24(%rax,%rcx), %xmm0
    movsd %xmm0, -16(%rbp)
    movsd -16(%rbp), %xmm1
    xorpd %xmm2, %xmm2
    cmpltsd %xmm1, %xmm2   # 0 < dp?
    # if dp<0 then negate
    movsd .Lzero(%rip), %xmm3
    cmpltsd %xmm3, %xmm1
    # branch logic: if dp<0, negate
    movapd %xmm1, %xmm4
    movsd .Lnegzero(%rip), %xmm5
    xorps %xmm5, %xmm4
    testb $1, %al   # not needed, we use cmov
    # Actually use SSE sign trick:
    movsd -16(%rbp), %xmm0
    movapd %xmm0, %xmm1
    movsd .Lnegzero(%rip), %xmm2
    andpd %xmm2, %xmm1       # sign mask
    xorps %xmm1, %xmm0
    movsd %xmm0, -16(%rbp)   # dp = |dp|
    
    # dp2
    movsd 144(%rax,%rcx), %xmm0   # Q(i+2,PRES)=56c+112+32
    subsd 72(%rax,%rcx), %xmm0    # Q(i-2) offset 56c+16+32 = 56c+48?
    # Actually offsets: Q(i+2) = 56c+112, Q(i-2)=56c-? need correct:
    # Q(i+2,PRES) = offset 56*(c+2)+32 = 56c+112+32=56c+144
    # Q(i-2,PRES) = offset 56*(c-2)+32 = 56c-112+32=56c-80
    # So let's compute properly:
    movsd 144(%rax,%rcx), %xmm0
    subsd -80(%rax,%rcx), %xmm0
    # abs
    movapd %xmm0, %xmm1
    movsd .Lnegzero(%rip), %xmm2
    andpd %xmm2, %xmm1
    xorps %xmm1, %xmm0
    movsd %xmm0, -24(%rbp)   # dp2
    
    # b = dp / max(dp2,1e-99)
    movsd .L1e99(%rip), %xmm1
    maxsd %xmm1, %xmm0
    movsd -16(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -32(%rbp)   # b
    
    # z = dp / (GAMC*PRES)
    movsd 56(%rax,%rcx), %xmm0   # Q(i,GAMC) offset 56c+32? Wait:
    # Q(i,GAMC) = offset 56c+5*8 = 56c+40
    # Q(i,PRES) = offset 56c+32
    # so compute:
    movsd 40(%rax,%rcx), %xmm0
    mulsd 32(%rax,%rcx), %xmm0
    movsd -16(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -40(%rbp)   # z
    
    # a = (0.85 - b) / 0.10
    movsd .Lp85(%rip), %xmm0
    subsd -32(%rbp), %xmm0
    divsd .Lp10(%rip), %xmm0
    # clamp: min(1), max(0)
    minpd .Lone(%rip), %xmm0
    maxpd .Lzero(%rip), %xmm0
    movsd %xmm0, -48(%rbp)   # a
    
    # f = 1.0
    movsd .Lone(%rip), %xmm0
    movsd %xmm0, -56(%rbp)   # f
    
    # if Q(i+1,VELX) < Q(i,VELX)
    # Q(i+1,VELX)=offset 56c+56+8 = 56c+64
    # Q(i,VELX)=offset 56c+8
    movsd 64(%rax,%rcx), %xmm0
    movsd 8(%rax,%rcx), %xmm1
    cmpltsd %xmm0, %xmm1    # if VELX_i > VELX_i+1 (reversed for compare?)
    # Actually test if Q(i+1) < Q(i), so if 64 < 8 is false
    # Let's just use comisd
    comisd %xmm1, %xmm0
    jae .skip_flat
    # if true:
    movsd -40(%rbp), %xmm0
    subsd .Lp75(%rip), %xmm0
    divsd .Lp50(%rip), %xmm0
    # fz = clamp
    minpd .Lone(%rip), %xmm0
    maxpd .Lzero(%rip), %xmm0
    # f = max(a, fz)
    maxsd -48(%rbp), %xmm0
    movsd %xmm0, -56(%rbp)
.skip_flat:
    # f = min(f,1)
    movsd -56(%rbp), %xmm0
    minpd .Lone(%rip), %xmm0
    movsd %xmm0, -56(%rbp)
    
    # reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    # But qm and qp are our local arrays
    movq -96(%rbp), %rax
    movq %r15, %rcx
    # we will loop v=0..6
    movsd -56(%rbp), %xmm8   # f
    movsd -128(%rbp), %xmm11 # smalldens
    movsd -136(%rbp), %xmm12 # smallpres
    # qm = %r13, qp = %r14
    
    xorl %ebx, %ebx          # v=0
.rec_loop:
    # compute s0..s4 for current v
    movsd 56(%rax,%rcx), %xmm0    # s0 = Q(c-2,v) offset 56c-56+8v
    movsd 112(%rax,%rcx), %xmm1   # s1 = Q(c-1,v) offset 56c+8v? let's recompute
    # Actually base offsets:
    # Q(c-2) = 56c-112, Q(c-1)=56c-56, Q(c)=56c, Q(c+1)=56c+56, Q(c+2)=56c+112
    # and +8v for variable v
    movsd 0(%rax,%rcx), %xmm2     # s2 = Q(c,v) offset 56c+8v
    movsd 56(%rax,%rcx), %xmm3    # s3 = Q(c+1,v) offset 56c+56+8v
    movsd 112(%rax,%rcx), %xmm4   # s4 = Q(c+2,v) offset 56c+112+8v
    # offsets using rcx=56c, so we add the shifts
    # We used rcx is 56c, so:
    movsd -112(%rax,%rcx), %xmm0  # s0
    movsd -56(%rax,%rcx), %xmm1   # s1
    movsd 0(%rax,%rcx), %xmm2     # s2
    movsd 56(%rax,%rcx), %xmm3    # s3
    movsd 112(%rax,%rcx), %xmm4   # s4
    addq $8*%rbx, %rax?  No, we'll use scaled offsets.
    # Better: for each v, we can add 8*ebx to these constants.
    # We'll do it in a loop but let's fix constants: we already have rcx=56c
    # we'll add %ebx*8 to each offset.
    shlq $3, %rbx
    movsd -112(%rax,%rcx,%rbx), %xmm0   # s0
    movsd -56(%rax,%rcx,%rbx), %xmm1    # s1
    movsd 0(%rax,%rcx,%rbx), %xmm2      # s2
    movsd 56(%rax,%rcx,%rbx), %xmm3     # s3
    movsd 112(%rax,%rcx,%rbx), %xmm4    # s4
    shrq $3, %rbx
    # Now compute cp1..cp3 and cm1..cm3 using xmm0..xmm4
    # cp1 = (2*s0 - 7*s1 + 11*s2)/6
    movapd %xmm0, %xmm5
    addpd %xmm5, %xmm5
    movapd %xmm1, %xmm6
    mulsd .Lseven(%rip), %xmm6
    subpd %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulsd .Leleven(%rip), %xmm6
    addpd %xmm6, %xmm5
    divsd .Lsix(%rip), %xmm5
    movapd %xmm5, %xmm13   # cp1
    # cp2 = (-s1 + 5*s2 + 2*s3)/6
    movapd %xmm1, %xmm5
    mulsd .Lnegone(%rip), %xmm5
    movapd %xmm2, %xmm6
    mulsd .Lfive(%rip), %xmm6
    addpd %xmm6, %xmm5
    movapd %xmm3, %xmm6
    mulsd .Ltwo(%rip), %xmm6
    addpd %xmm6, %xmm5
    divsd .Lsix(%rip), %xmm5
    movapd %xmm5, %xmm14   # cp2
    # cp3 = (2*s2 + 5*s3 - s4)/6
    movapd %xmm2, %xmm5
    addpd %xmm5, %xmm5
    movapd %xmm3, %xmm6
    mulsd .Lfive(%rip), %xmm6
    addpd %xmm6, %xmm5
    movapd %xmm4, %xmm6
    mulsd .Lnegone(%rip), %xmm6
    addpd %xmm6, %xmm5
    divsd .Lsix(%rip), %xmm5
    movapd %xmm5, %xmm15   # cp3
    # cm1 = (-s0 + 5*s1 + 2*s2)/6
    movapd %xmm0, %xmm5
    mulsd .Lnegone(%rip), %xmm5
    movapd %xmm1, %xmm6
    mulsd .Lfive(%rip), %xmm6
    addpd %xmm6, %xmm5
    movapd %xmm2, %xmm6
    mulsd .Ltwo(%rip), %xmm6
    addpd %xmm6, %xmm5
    divsd .Lsix(%rip), %xmm5
    movapd %xmm5, -64(%rbp)   # cm1
    # cm2 = (2*s1 + 5*s2 - s3)/6
    movapd %xmm1, %xmm5
    addpd %xmm5, %xmm5
    movapd %xmm2, %xmm6
    mulsd .Lfive(%rip), %xmm6
    addpd %xmm6, %xmm5
    movapd %xmm3, %xmm6
    mulsd .Lnegone(%rip), %xmm6
    addpd %xmm6, %xmm5
    divsd .Lsix(%rip), %xmm5
    movapd %xmm5, -72(%rbp)   # cm2
    # cm3 = (11*s2 - 7*s3 + 2*s4)/6
    movapd %xmm2, %xmm5
    mulsd .Leleven(%rip), %xmm5
    movapd %xmm3, %xmm6
    mulsd .Lseven(%rip), %xmm6
    subpd %xmm6, %xmm5
    movapd %xmm4, %xmm6
    mulsd .Ltwo(%rip), %xmm6
    addpd %xmm6, %xmm5
    divsd .Lsix(%rip), %xmm5
    movapd %xmm5, -80(%rbp)   # cm3
    
    # compute b1,b2,b3
    movapd %xmm0, %xmm5
    movapd %xmm1, %xmm6
    addpd %xmm6, %xmm6
    subpd %xmm6, %xmm5       # t = s0 - 2*s1
    addpd %xmm2, %xmm5       # + s2 = t
    movapd %xmm5, %xmm6
    mulsd %xmm6, %xmm6       # t*t
    mulsd .L1312(%rip), %xmm6
    movapd %xmm0, %xmm7
    movapd %xmm1, %xmm8
    mulsd .Lfour(%rip), %xmm8
    subpd %xmm8, %xmm7
    movapd %xmm2, %xmm8
    mulsd .Lthree(%rip), %xmm8
    addpd %xmm8, %xmm7       # u = s0 - 4*s1 + 3*s2
    movapd %xmm7, %xmm8
    mulsd %xmm8, %xmm8       # u*u
    mulsd .Lp25(%rip), %xmm8
    addpd %xmm8, %xmm6       # b1 = 13/12*t*t + 0.25*u*u
    movapd %xmm6, -88(%rbp)  # b1
    # b2
    movapd %xmm1, %xmm5
    movapd %xmm2, %xmm6
    addpd %xmm6, %xmm6
    subpd %xmm6, %xmm5       # t = s1 - 2*s2
    addpd %xmm3, %xmm5       # +s3
    movapd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .L1312(%rip), %xmm6
    movapd %xmm1, %xmm7
    subpd %xmm3, %xmm7       # u = s1 - s3
    movapd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .Lp25(%rip), %xmm8
    addpd %xmm8, %xmm6
    movapd %xmm6, -96(%rbp)  # b2
    # b3
    movapd %xmm2, %xmm5
    movapd %xmm3, %xmm6
    addpd %xmm6, %xmm6
    subpd %xmm6, %xmm5       # t = s2 - 2*s3
    addpd %xmm4, %xmm5       # +s4
    movapd %xmm5, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .L1312(%rip), %xmm6
    movapd %xmm2, %xmm7
    mulsd .Lthree(%rip), %xmm7
    movapd %xmm3, %xmm8
    mulsd .Lfour(%rip), %xmm8
    subpd %xmm8, %xmm7
    addpd %xmm4, %xmm7       # u = 3*s2 - 4*s3 + s4
    movapd %xmm7, %xmm8
    mulsd %xmm8, %xmm8
    mulsd .Lp25(%rip), %xmm8
    addpd %xmm8, %xmm6
    movapd %xmm6, -104(%rbp) # b3
    
    # tau = |b1 - b3|
    movsd -88(%rbp), %xmm0
    subsd -104(%rbp), %xmm0
    movapd %xmm0, %xmm1
    movsd .Lnegzero(%rip), %xmm2
    andpd %xmm2, %xmm1
    xorps %xmm1, %xmm0
    movapd %xmm0, %xmm10    # tau
    
    # b1 = 1 + tau/(b1+1e-36)
    movsd -88(%rbp), %xmm0
    addsd .L1e36(%rip), %xmm0
    movapd %xmm10, %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    movsd %xmm1, -88(%rbp)
    # b2 similar
    movsd -96(%rbp), %xmm0
    addsd .L1e36(%rip), %xmm0
    movapd %xmm10, %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    movsd %xmm1, -96(%rbp)
    # b3
    movsd -104(%rbp), %xmm0
    addsd .L1e36(%rip), %xmm0
    movapd %xmm10, %xmm1
    divsd %xmm0, %xmm1
    addsd .Lone(%rip), %xmm1
    movsd %xmm1, -104(%rbp)
    
    # w1=0.1*b1, w2=0.6*b2, w3=0.3*b3
    movsd -88(%rbp), %xmm0
    mulsd .Lp1(%rip), %xmm0
    movsd %xmm0, -112(%rbp)
    movsd -96(%rbp), %xmm0
    mulsd .Lp6(%rip), %xmm0
    movsd %xmm0, -120(%rbp)
    movsd -104(%rbp), %xmm0
    mulsd .Lp3(%rip), %xmm0
    movsd %xmm0, -128(%rbp)
    # sum
    movsd -112(%rbp), %xmm0
    addsd -120(%rbp), %xmm0
    addsd -128(%rbp), %xmm0
    movsd %xmm0, -136(%rbp)
    # up = w1/sum*cp1 + w2/sum*cp2 + w3/sum*cp3
    movsd -112(%rbp), %xmm0
    divsd -136(%rbp), %xmm0
    mulsd %xmm13, %xmm0     # cp1
    movsd -120(%rbp), %xmm1
    divsd -136(%rbp), %xmm1
    mulsd %xmm14, %xmm1
    addpd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1
    divsd -136(%rbp), %xmm1
    mulsd %xmm15, %xmm1
    addpd %xmm1, %xmm0
    movapd %xmm0, %xmm9      # up
    
    # w1=0.3*b1, w2=0.6*b2, w3=0.1*b3
    movsd -88(%rbp), %xmm0
    mulsd .Lp3(%rip), %xmm0
    movsd %xmm0, -112(%rbp)
    movsd -96(%rbp), %xmm0
    mulsd .Lp6(%rip), %xmm0
    movsd %xmm0, -120(%rbp)
    movsd -104(%rbp), %xmm0
    mulsd .Lp1(%rip), %xmm0
    movsd %xmm0, -128(%rbp)
    movsd -112(%rbp), %xmm0
    addsd -120(%rbp), %xmm0
    addsd -128(%rbp), %xmm0
    movsd %xmm0, -136(%rbp)
    # um = ...
    movsd -112(%rbp), %xmm0
    divsd -136(%rbp), %xmm0
    mulsd -64(%rbp), %xmm0   # cm1
    movsd -120(%rbp), %xmm1
    divsd -136(%rbp), %xmm1
    mulsd -72(%rbp), %xmm1
    addpd %xmm1, %xmm0
    movsd -128(%rbp), %xmm1
    divsd -136(%rbp), %xmm1
    mulsd -80(%rbp), %xmm1
    addpd %xmm1, %xmm0
    movapd %xmm0, %xmm10     # um
    
    # um = f*um + (1-f)*s2
    movsd %xmm8, %xmm0       # f
    mulsd %xmm10, %xmm0
    movsd .Lone(%rip), %xmm1
    subsd %xmm8, %xmm1
    mulsd %xmm2, %xmm1       # s2
    addpd %xmm1, %xmm0
    movapd %xmm0, %xmm10
    # up = f*up + (1-f)*s2
    movsd %xmm8, %xmm0
    mulsd %xmm9, %xmm0
    movsd .Lone(%rip), %xmm1
    subsd %xmm8, %xmm1
    mulsd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    movapd %xmm0, %xmm9
    
    # if (up-s2)*(s2-um) <=0 then set both to s2
    movapd %xmm9, %xmm0
    subpd %xmm2, %xmm0
    movapd %xmm2, %xmm1
    subpd %xmm10, %xmm1
    mulpd %xmm0, %xmm1
    xorpd %xmm0, %xmm0
    cmpltsd %xmm1, %xmm0    # if product >0 skip
    # Actually test <=0: if sign bit set or zero
    movapd %xmm1, %xmm3
    movq $0x8000000000000000, %rax
    movq %rax, %xmm4
    andpd %xmm4, %xmm3
    testq %rax, %rax  # just check sign bit of xmm3 high word? We'll do simpler:
    # use ucomisd with zero
    movsd .Lzero(%rip), %xmm5
    ucomisd %xmm1, %xmm5
    jb .no_trim   # if 0 < product jump (product positive)
    # else trim:
    movapd %xmm2, %xmm9
    movapd %xmm2, %xmm10
.no_trim:
    
    # store qm[v]=um, qp[v]=up
    movq %r13, %rdx
    movq %r14, %rsi
    movq %rbx, %rax
    shlq $3, %rax
    movsd %xmm10, (%rdx,%rax)
    movsd %xmm9, (%rsi,%rax)
    
    incq %rbx
    cmpq $7, %rbx
    jl .rec_loop
    
    # after loop, apply density/pressure floors
    # qm[DENS] < smalldens -> set
    movsd (%r13), %xmm0
    comisd %xmm0, %xmm11   # smalldens < qm?
    jbe .skip1
    movsd %xmm11, (%r13)
.skip1:
    # qm[PRES] < smallpres -> set (offset 4*8=32)
    movsd 32(%r13), %xmm0
    comisd %xmm0, %xmm12
    jbe .skip2
    movsd %xmm12, 32(%r13)
.skip2:
    movsd (%r14), %xmm0
    comisd %xmm0, %xmm11
    jbe .skip3
    movsd %xmm11, (%r14)
.skip3:
    movsd 32(%r14), %xmm0
    comisd %xmm0, %xmm12
    jbe .skip4
    movsd %xmm12, 32(%r14)
.skip4:
    
    # Now: if c >= 0 compute flux
    cmpq $0, %r15
    jl .skip_flux
    # riemann(prevp, qm, hybrid && (shock[c]||shock[c+1]), tiny, F)
    # prevp = %r12, qm = %r13
    # We'll implement riemann inline, with small local arrays
    # We'll load prevp and qm start addresses
    # allocate ul[5], ur[5], fl[5], fr[5], us[5] on stack relative rsp
    subq $120, %rsp
    # ul at 0, ur at 40, fl at 80, fr at 120, us at 160 — but rsp moved; we'll use offsets from rsp
    # We'll store pointers in registers:
    movq %rsp, %rbx          # ul
    leaq 40(%rsp), %rcx      # ur
    leaq 80(%rsp), %rdx      # fl
    leaq 120(%rsp), %rsi     # fr
    leaq 160(%rsp), %rdi     # us
    
    # m = min(DENS_L, DENS_R, PRES_L, PRES_R)
    movsd (%r12), %xmm0
    movsd 0(%r13), %xmm1
    minpd %xmm1, %xmm0
    movsd 32(%r12), %xmm1
    minpd %xmm1, %xmm0
    movsd 32(%r13), %xmm1
    minpd %xmm1, %xmm0
    comisd -120(%rbp), %xmm0  # tiny
    jae .skip_riemann_0
    # if m<tiny: set F[0..4]=0
    xorl %eax,%eax
.loop_zero:
    movsd .Lzero(%rip), %xmm0
    movq -152(%rbp), %rdx
    movq %rax, %rcx
    shlq $3, %rcx
    movsd %xmm0, (%rdx,%rcx)
    incq %rax
    cmpq $5, %rax
    jl .loop_zero
    jmp .riemann_done_0
.skip_riemann_0:
    # al, ar
    movsd 40(%r12), %xmm0    # GAMC_L
    movsd 32(%r12), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%r12), %xmm1
    divsd %xmm1, %xmm0
    cvtsd2ss? no
    sqrtpd %xmm0, %xmm0
    movapd %xmm0, %xmm14     # al
    movsd 40(%r13), %xmm0
    movsd 32(%r13), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%r13), %xmm1
    divsd %xmm1, %xmm0
    sqrtpd %xmm0, %xmm0
    movapd %xmm0, %xmm15     # ar
    # sl = min(VELX_L - al, VELX_R - ar)
    movsd 8(%r12), %xmm0
    subsd %xmm14, %xmm0
    movsd 8(%r13), %xmm1
    subsd %xmm15, %xmm1
    minpd %xmm1, %xmm0
    movapd %xmm0, %xmm8      # sl
    # sr = max(VELX_L + al, VELX_R + ar)
    movsd 8(%r12), %xmm0
    addsd %xmm14, %xmm0
    movsd 8(%r13), %xmm1
    addsd %xmm15, %xmm1
    maxpd %xmm1, %xmm0
    movapd %xmm0, %xmm9      # sr
    
    # cons(L,ul) etc
    movq %r12, %rax
    movq %rbx, %rdx
    call .cons_helper
    movq %r13, %rax
    movq %rcx, %rdx
    call .cons_helper
    # phys
    movq %r12, %rax
    movq %rbx, %rdx
    movq %rdx, %rsi
    call .phys_helper
    movq %r13, %rax
    movq %rcx, %rdx
    movq %rdx, %rsi
    call .phys_helper
    
    # test hybrid flag
    cmpl $0, -108(%rbp)
    je .hll_eq_0
    # hybrid==1: compute shock flag
    movq -104(%rbp), %rax
    movq %r15, %rcx
    movq (%rax,%rcx,8), %rdx  # shock[c]
    movq 8(%rax,%rcx,8), %rcx # shock[c+1]
    orq %rcx, %rdx
    testq %rdx, %rdx
    jz .hll_eq_0    # if 0, use non-hll path as well
    # else proceed with HLL path
.hll_on:
    # if sl>0: F=fl
    comisd .Lzero(%rip), %xmm8
    jbe .hll_not_pos
    # copy fl to F
    movq %rdx, %rax
    movq %rbx, %rdx
    movq -152(%rbp), %rsi
    xorl %ecx,%ecx
.hll_copy_fl:
    movsd (%rdx,%rcx,8), %xmm0
    movsd %xmm0, (%rsi,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .hll_copy_fl
    jmp .riemann_done_0
.hll_not_pos:
    # else if sr<0: F=fr
    comisd .Lzero(%rip), %xmm9
    jae .hll_mid
    movq %rcx, %rdx   # fr at 120
    movq -152(%rbp), %rsi
    xorl %ecx,%ecx
.hll_copy_fr:
    movsd (%rdx,%rcx,8), %xmm0
    movsd %xmm0, (%rsi,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .hll_copy_fr
    jmp .riemann_done_0
.hll_mid:
    # F = (sr*fl - sl*fr + sr*sl*(ur-ul))/(sr-sl)
    movapd %xmm9, %xmm10   # sr
    movapd %xmm8, %xmm11   # sl
    subpd %xmm11, %xmm10   # sr-sl
    xorl %ecx,%ecx
.hll_loop:
    movq %rcx, %rax
    movsd (%rdx,%rax,8), %xmm0   # fl
    mulsd %xmm9, %xmm0
    movsd 120(%rsp,%rax,8), %xmm1 # fr
    mulsd %xmm8, %xmm1
    subpd %xmm1, %xmm0
    # sr*sl*(ur-ul)
    movsd 40(%rsp,%rax,8), %xmm2 # ur
    movsd (%rsp,%rax,8), %xmm3   # ul
    subpd %xmm3, %xmm2
    mulsd %xmm8, %xmm2
    mulsd %xmm9, %xmm2
    addpd %xmm2, %xmm0
    divsd %xmm10, %xmm0
    movq -152(%rbp), %rsi
    movsd %xmm0, (%rsi,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .hll_loop
    jmp .riemann_done_0
.hll_eq_0:
    # non-hll path (HLLC)
    comisd .Lzero(%rip), %xmm8
    jb .nonhll_check_sr
    # if sl>=0: F=fl
    movq %rbx, %rdx
    movq -152(%rbp), %rsi
    xorl %ecx,%ecx
.nonhll_sl_pos:
    movsd (%rdx,%rcx,8), %xmm0
    movsd %xmm0, (%rsi,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .nonhll_sl_pos
    jmp .riemann_done_0
.nonhll_check_sr:
    comisd .Lzero(%rip), %xmm9
    jae .nonhll_mid
    # sr<0: F=fr
    movq %rcx, %rdx
    movq -152(%rbp), %rsi
    xorl %ecx,%ecx
.nonhll_sr_neg:
    movsd (%rdx,%rcx,8), %xmm0
    movsd %xmm0, (%rsi,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .nonhll_sr_neg
    jmp .riemann_done_0
.nonhll_mid:
    # lm = L_DENS*(sl - L_VELX)
    movsd (%r12), %xmm0
    movsd 8(%r12), %xmm1
    movapd %xmm8, %xmm2
    subpd %xmm1, %xmm2
    mulsd %xmm2, %xmm0
    movapd %xmm0, %xmm13   # lm
    # rm = R_DENS*(sr - R_VELX)
    movsd (%r13), %xmm0
    movsd 8(%r13), %xmm1
    movapd %xmm9, %xmm2
    subpd %xmm1, %xmm2
    mulsd %xmm2, %xmm0
    movapd %xmm0, %xmm12   # rm
    # contact = (rm*R_VELX - lm*L_VELX + L_PRES - R_PRES)/(rm-lm)
    movapd %xmm12, %xmm0
    mulsd 8(%r13), %xmm0
    movapd %xmm13, %xmm1
    mulsd 8(%r12), %xmm1
    subpd %xmm1, %xmm0
    movsd 32(%r12), %xmm1
    addpd %xmm1, %xmm0
    movsd 32(%r13), %xmm1
    subpd %xmm1, %xmm0
    movapd %xmm12, %xmm1
    subpd %xmm13, %xmm1
    divsd %xmm1, %xmm0
    movapd %xmm0, %xmm10   # contact
    # pstar = lm*(contact - L_VELX) + L_PRES
    movapd %xmm10, %xmm0
    subsd 8(%r12), %xmm0
    mulsd %xmm13, %xmm0
    addsd 32(%r12), %xmm0
    movapd %xmm0, %xmm11   # pstar
    # if contact>=0: star(L,...)
    comisd .Lzero(%rip), %xmm10
    jb .nonhll_contact_neg
    # star(L, ul, sl, contact, pstar, us)
    movq %r12, %rax
    movq %rbx, %rdx
    movapd %xmm8, %xmm0
    movapd %xmm10, %xmm1
    movapd %xmm11, %xmm2
    movq %rdi, %rcx
    call .star_helper
    # F = fl + sl*(us - ul)
    xorl %ecx,%ecx
.nonhll_left_loop:
    movq %rcx, %rax
    movsd 80(%rsp,%rax,8), %xmm0  # fl
    movsd (%rdi,%rax,8), %xmm1    # us
    movsd (%rbx,%rax,8), %xmm2    # ul
    subpd %xmm2, %xmm1
    mulsd %xmm8, %xmm1
    addpd %xmm1, %xmm0
    movq -152(%rbp), %rsi
    movsd %xmm0, (%rsi,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .nonhll_left_loop
    jmp .riemann_done_0
.nonhll_contact_neg:
    # star(R, ur, sr, contact, pstar, us)
    movq %r13, %rax
    movq %rcx, %rdx   # ur at 40(%rsp) already
    movapd %xmm9, %xmm0
    movapd %xmm10, %xmm1
    movapd %xmm11, %xmm2
    movq %rdi, %rcx
    call .star_helper
    # F = fr + sr*(us - ur)
    xorl %ecx,%ecx
.nonhll_right_loop:
    movq %rcx, %rax
    movsd 120(%rsp,%rax,8), %xmm0 # fr
    movsd (%rdi,%rax,8), %xmm1    # us
    movsd 40(%rsp,%rax,8), %xmm2  # ur
    subpd %xmm2, %xmm1
    mulsd %xmm9, %xmm1
    addpd %xmm1, %xmm0
    movq -152(%rbp), %rsi
    movsd %xmm0, (%rsi,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .nonhll_right_loop
    jmp .riemann_done_0
    
.riemann_done_0:
    addq $120, %rsp   # free local arrays
    
    # cvisc != 0: add viscous flux
    movsd -144(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .skip_visc
    # d = a[VELX] - b[VELX], with a=Q(c-1), b=Q(c)
    movq -96(%rbp), %rax
    # a: offset 56*(c-1)+8 = 56c-56+8 = 56c-48
    # b: offset 56c+8
    movsd -48(%rax,%rcx), %xmm0   # a[VELX] (with rcx=56c)
    movsd 8(%rax,%rcx), %xmm1
    subpd %xmm1, %xmm0
    # nu = cvisc * max(d,0)
    maxpd .Lzero(%rip), %xmm0
    mulsd -144(%rbp), %xmm0
    movapd %xmm0, %xmm8   # nu
    # compute ua, ub using cons for a and b
    subq $80, %rsp
    movq %rsp, %r12       # ua
    leaq 40(%rsp), %r13   # ub
    movq %rax, %rdx
    movq %r12, %rsi
    call .cons_helper
    movq %rax, %rdx
    movq %r13, %rsi
    call .cons_helper
    # F[v] += nu*(ua[v]-ub[v])
    xorl %ecx,%ecx
.visc_loop:
    movq %rcx, %rax
    movsd (%r12,%rax,8), %xmm0
    subsd (%r13,%rax,8), %xmm0
    mulsd %xmm8, %xmm0
    movq -152(%rbp), %rdx
    movsd (%rdx,%rcx,8), %xmm1
    addpd %xmm1, %xmm0
    movsd %xmm0, (%rdx,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .visc_loop
    addq $80, %rsp
    movq -96(%rbp), %rax   # restore q
.skip_visc:
    jmp .skip_flux_end
.skip_flux:
    # nothing
.skip_flux_end:
    # update prevp[v]=qp[v]
    movq %r14, %rax
    movq %r12, %rdx
    xorl %ecx,%ecx
.update_prev:
    movsd (%rax,%rcx,8), %xmm0
    movsd %xmm0, (%rdx,%rcx,8)
    incq %rcx
    cmpq $7, %rcx
    jl .update_prev
    
    incq %r15
    movq -88(%rbp), %rax
    cmpq %rax, %r15
    jle .loop_c
    
    # epilogue
    addq $128, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

# Helper: cons(const double *q, double *u)
.cons_helper:
    movsd (%rdi), %xmm0            # DENS
    movsd %xmm0, (%rsi)            # u0 = rho
    movsd 8(%rdi), %xmm1           # velx
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%rsi)
    movsd 16(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%rsi)
    movsd 24(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%rsi)
    # 0.5*rho*(vx^2+vy^2+vz^2)+RHOE
    movsd 8(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rdi), %xmm2
    mulsd %xmm2, %xmm2
    addpd %xmm2, %xmm1
    movsd 24(%rdi), %xmm2
    mulsd %xmm2, %xmm2
    addpd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd .Lp5(%rip), %xmm1
    addsd 48(%rdi), %xmm1
    movsd %xmm1, 32(%rsi)
    ret

# Helper: phys(const double *q, const double *u, double *f)
.phys_helper:
    movsd 8(%rdi), %xmm0   # un
    xorl %ecx,%ecx
.phys_loop:
    movsd (%rsi,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx,%rcx,8)
    incq %rcx
    cmpq $5, %rcx
    jl .phys_loop
    # f[1] += PRES
    movsd 32(%rdi), %xmm1
    movsd 8(%rdx), %xmm0
    addpd %xmm1, %xmm0
    movsd %xmm0, 8(%rdx)
    # f[4] = (u[4]+PRES)*un
    movsd 32(%rsi), %xmm0
    addsd 32(%rdi), %xmm0
    mulsd %xmm0, %xmm1
    movsd %xmm1, 32(%rdx)
    ret

# Helper: star(const double *q, const double *u, double bound, double contact, double pstar, double *us)
.star_helper:
    # us[0] = q[DENS]*(bound - un)/(bound-contact)
    movsd 8(%rdi), %xmm3
    movapd %xmm0, %xmm4
    subpd %xmm3, %xmm4     # bound-un
    movapd %xmm1, %xmm5
    subpd %xmm3, %xmm5     # bound-contact
    movsd (%rdi), %xmm3
    mulsd %xmm4, %xmm3
    divsd %xmm5, %xmm3
    movsd %xmm3, (%rcx)
    # us[2] = u[2]* (bound-un)/(bound-contact)  — same factor
    movsd 16(%rsi), %xmm3
    mulsd %xmm4, %xmm3
    divsd %xmm5, %xmm3
    movsd %xmm3, 16(%rcx)
    # us[3] similarly
    movsd 24(%rsi), %xmm3
    mulsd %xmm4, %xmm3
    divsd %xmm5, %xmm3
    movsd %xmm3, 24(%rcx)
    # us[1] = us[0]*contact
    movsd (%rcx), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, 8(%rcx)
    # us[4] = (u[4]* (bound-un) + pstar*contact - q[PRES]*un) / (bound-contact)
    movsd 32(%rsi), %xmm3
    mulsd %xmm4, %xmm3
    movapd %xmm2, %xmm6
    mulsd %xmm1, %xmm6
    addpd %xmm6, %xmm3
    movsd 32(%rdi), %xmm6
    mulsd %xmm0, %xmm6   # q[PRES]*un? but un is q[VELX]
    # Actually un = q[VELX] = 8(%rdi)
    movsd 8(%rdi), %xmm7
    mulsd %xmm6, %xmm7
    subpd %xmm7, %xmm3
    divsd %xmm5, %xmm3
    movsd %xmm3, 32(%rcx)
    ret

.section .rodata
.align 8
.Lzero: .double 0.0
.Lone:  .double 1.0
.Lnegzero: .double -0.0
.Lp10: .double 0.10
.Lp50: .double 0.50
.Lp75: .double 0.75
.Lp85: .double 0.85
.L1e99: .double 1e-99
.L1e36: .double 1e-36
.Lp1: .double 0.1
.Lp3: .double 0.3
.Lp5: .double 0.5
.Lp6: .double 0.6
.Lp25: .double 0.25
.Lsix: .double 6.0
.Lfive: .double 5.0
.Lfour: .double 4.0
.Lthree: .double 3.0
.Ltwo: .double 2.0
.Lseven: .double 7.0
.Leleven: .double 11.0
.Lnegone: .double -1.0
.L1312: .double 13.0/12.0
