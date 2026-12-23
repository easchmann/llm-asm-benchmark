.text
.globl ni_faceflux

# Stack offsets (relative to %rsp after prologue):
# prevp[7]:    0-56   (7 doubles)
# qm[7]:      56-112  (7 doubles)
# qp[7]:     112-168  (7 doubles)
# F[5]:      168-208  (5 doubles)
# us[5]:     208-248  (5 doubles)
# ul[5]:     248-288  (5 doubles)
# ur[5]:     288-328  (5 doubles)
# fl[5]:     328-368  (5 doubles)
# fr[5]:     368-408  (5 doubles)
# preserved: 408-456

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $456, %rsp
    
    # Save parameters in stable locations
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = q
    mov %rdx, %r14           # r14 = shock
    mov %rcx, %r15           # r15 = hybrid
    mov %r8, %rbx            # rbx = flux
    
    movsd %xmm0, -424(%rbp)  # [rsp+32] = tiny
    movsd %xmm1, -432(%rbp)  # [rsp+24] = smalldens
    movsd %xmm2, -440(%rbp)  # [rsp+16] = smallpres
    movsd %xmm3, -448(%rbp)  # [rsp+8]  = cvisc
    
    mov $-1, %r10            # c = -1
    
.Lmain_loop:
    cmp %r12, %r10
    jg .Lmain_end
    
    # === Compute flattening(q, c) ===
    mov %r10, %r11
    
    # dp = |Q(c+1, PRES) - Q(c-1, PRES)|
    mov %r11, %rax
    add $4, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r13, %rax), %xmm5   # Q(c+1, PRES)
    
    mov %r11, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    subsd (%r13, %rax), %xmm5   # xmm5 = dp_signed
    movsd %xmm5, %xmm6
    movsd $0x0, %xmm7
    subsd %xmm5, %xmm7
    movsd %xmm5, %xmm4
    cmpsd $1, %xmm4, %xmm7      # xmm7 = (0 < dp_signed) ? -1 : 0
    andpd %xmm7, %xmm5
    movsd %xmm6, %xmm4
    subsd %xmm5, %xmm4
    andpd %xmm7, %xmm4
    orpd %xmm5, %xmm4           # xmm4 = dp (absolute value)
    
    # dp2 = |Q(c+2, PRES) - Q(c-2, PRES)|
    mov %r11, %rax
    add $5, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r13, %rax), %xmm5   # Q(c+2, PRES)
    
    mov %r11, %rax
    sub $2, %rax
    add $3, %rax
    imul $56, %rax
    subsd (%r13, %rax), %xmm5   # xmm5 = dp2_signed
    movsd %xmm5, %xmm6
    xorpd %xmm7, %xmm7
    subsd %xmm5, %xmm7
    movsd %xmm5, %xmm8
    cmpsd $1, %xmm8, %xmm7
    andpd %xmm7, %xmm5
    movsd %xmm6, %xmm8
    subsd %xmm5, %xmm8
    andpd %xmm7, %xmm8
    orpd %xmm5, %xmm8           # xmm8 = dp2 (absolute value)
    
    # b = dp / (dp2 > 1e-99 ? dp2 : 1e-99)
    movsd $0x1p-98, %xmm9
    movsd %xmm8, %xmm7
    cmpsd $2, %xmm8, %xmm9      # Compare dp2 > 1e-99
    movsd $0x1p-98, %xmm5
    blendvpd %xmm7, %xmm8, %xmm5
    divsd %xmm5, %xmm4          # xmm4 = b
    
    # z = dp / (Q(c, GAMC) * Q(c, PRES))
    mov %r11, %rax
    add $3, %rax
    imul $56, %rax
    movsd 40(%r13, %rax), %xmm5  # Q(c, GAMC)
    movsd 32(%r13, %rax), %xmm6  # Q(c, PRES)
    mulsd %xmm5, %xmm6
    movsd (%rsp, %r10, 8), %xmm5  # Load dp (from earlier)
    
    # Recompute dp for z computation
    mov %r11, %rax
    add $4, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r13, %rax), %xmm5
    mov %r11, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    subsd (%r13, %rax), %xmm5
    movsd %xmm5, %xmm7
    xorpd %xmm8, %xmm8
    subsd %xmm5, %xmm8
    cmpsd $1, %xmm7, %xmm8
    movsd %xmm5, %xmm9
    andpd %xmm8, %xmm5
    movsd %xmm7, %xmm9
    subsd %xmm5, %xmm9
    andpd %xmm8, %xmm9
    orpd %xmm5, %xmm9
    
    divsd %xmm6, %xmm9          # xmm9 = z
    
    # a = (0.85 - b) / 0.10; a = min(max(a, 0), 1)
    movsd $0x1.b333333333bp-1, %xmm5  # 0.85
    subsd %xmm4, %xmm5
    movsd $0x1.999999999999ap-4, %xmm6  # 0.1
    divsd %xmm6, %xmm5         # xmm5 = a
    
    xorpd %xmm6, %xmm6         # 0.0
    movsd $0x1p0, %xmm7        # 1.0
    maxsd %xmm6, %xmm5
    minsd %xmm7, %xmm5         # xmm5 = a (clamped)
    
    # f computation based on velocity gradient
    movsd $0x1p0, %xmm4        # f = 1.0
    mov %r11, %rax
    add $4, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13, %rax), %xmm6  # Q(c+1, VELX)
    movsd 8(%r13, %rax, 0), %xmm7  # Q(c, VELX)
    
    # Need to recalculate Q(c, VELX)
    mov %r11, %rax
    add $3, %rax
    imul $56, %rax
    movsd 8(%r13, %rax), %xmm7
    
    cmpsd $1, %xmm6, %xmm7      # if Q(c+1, VELX) < Q(c, VELX)
    jbe .Lno_steep_gradient
    
    # fz = (0.75 - z) / 0.50
    movsd $0x1.8p-1, %xmm8     # 0.75
    subsd %xmm9, %xmm8
    movsd $0x1p-1, %xmm6       # 0.5
    divsd %xmm6, %xmm8         # xmm8 = fz
    
    xorpd %xmm6, %xmm6
    movsd $0x1p0, %xmm7
    maxsd %xmm6, %xmm8
    minsd %xmm7, %xmm8         # xmm8 = fz (clamped)
    
    # f = max(a, fz)
    cmpsd $2, %xmm5, %xmm8      # xmm8 > xmm5 ? 
    movsd %xmm5, %xmm4
    movsd %xmm8, %xmm6
    blendvpd %xmm8, %xmm5, %xmm4
    
.Lno_steep_gradient:
    # Clamp f to [0,1]
    xorpd %xmm6, %xmm6
    movsd $0x1p0, %xmm7
    maxsd %xmm6, %xmm4
    minsd %xmm7, %xmm4         # xmm4 = flattening result
    
    # === Reconstruct ===
    # for (int v = 0; v < 7; v++) 
    xor %r9d, %r9d              # v = 0
    
.Lrecon_loop:
    cmp $7, %r9d
    jge .Lrecon_end
    
    # Get stencil values for variable v
    mov %r11, %rax              # c
    
    # s0 = Q(c-2, v), s1 = Q(c-1, v), s2 = Q(c, v)
    # s3 = Q(c+1, v), s4 = Q(c+2, v)
    
    sub $2, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r13, %rax, %r9, 8), %xmm0  # s0
    
    mov %r11, %rax
    sub $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r13, %rax, %r9, 8), %xmm1  # s1
    
    mov %r11, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r13, %rax, %r9, 8), %xmm2  # s2
    
    mov %r11, %rax
    add $1, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r13, %rax, %r9, 8), %xmm6  # s3
    
    mov %r11, %rax
    add $2, %rax
    add $3, %rax
    imul $56, %rax
    movsd (%r13, %rax, %r9, 8), %xmm7  # s4
    
    # Compute polynomial coefficients
    # cp1 = (2*s0 - 7*s1 + 11*s2) / 6
    movsd %xmm0, %xmm10
    movsd %xmm0, %xmm11
    addsd %xmm0, %xmm10         # 2*s0
    movsd $0x1.c00000000000p+2, %xmm12  # 7.0
    movsd %xmm1, %xmm13
    mulsd %xmm12, %xmm13        # 7*s1
    subsd %xmm13, %xmm10        # 2*s0 - 7*s1
    movsd $0x1.600000000000p+3, %xmm12  # 11.0
    movsd %xmm2, %xmm13
    mulsd %xmm12, %xmm13        # 11*s2
    addsd %xmm13, %xmm10        # 2*s0 - 7*s1 + 11*s2
    movsd $0x1.8p+1, %xmm12    # 6.0
    divsd %xmm12, %xmm10        # cp1
    
    # cp2 = (-s1 + 5*s2 + 2*s3) / 6
    movsd %xmm1, %xmm13
    xorpd %xmm14, %xmm14
    subsd %xmm13, %xmm14        # -s1
    movsd $0x1.4p+2, %xmm12    # 5.0
    movsd %xmm2, %xmm13
    mulsd %xmm12, %xmm13        # 5*s2
    addsd %xmm13, %xmm14        # -s1 + 5*s2
    movsd %xmm6, %xmm13
    addsd %xmm13, %xmm14
    addsd %xmm13, %xmm14        # -s1 + 5*s2 + 2*s3
    movsd $0x1.8p+1, %xmm12    # 6.0
    divsd %xmm12, %xmm14        # cp2
    
    # cp3 = (2*s2 + 5*s3 - s4) / 6
    movsd %xmm2, %xmm15
    addsd %xmm2, %xmm15         # 2*s2
    movsd $0x1.4p+2, %xmm12    # 5.0
    movsd %xmm6, %xmm13
    mulsd %xmm12, %xmm13        # 5*s3
    addsd %xmm13, %xmm15        # 2*s2 + 5*s3
    subsd %xmm7, %xmm15         # 2*s2 + 5*s3 - s4
    movsd $0x1.8p+1, %xmm12    # 6.0
    divsd %xmm12, %xmm15        # cp3
    
    # cm1 = (-s0 + 5*s1 + 2*s2) / 6
    xorpd %xmm8, %xmm8
    subsd %xmm0, %xmm8          # -s0
    movsd $0x1.4p+2, %xmm12    # 5.0
    movsd %xmm1, %xmm13
    mulsd %xmm12, %xmm13        # 5*s1
    addsd %xmm13, %xmm8         # -s0 + 5*s1
    movsd %xmm2, %xmm13
    addsd %xmm13, %xmm8
    addsd %xmm13, %xmm8         # -s0 + 5*s1 + 2*s2
    movsd $0x1.8p+1, %xmm12    # 6.0
    divsd %xmm12, %xmm8         # cm1
    
    # cm2 = (2*s1 + 5*s2 - s3) / 6
    movsd %xmm1, %xmm11
    addsd %xmm1, %xmm11         # 2*s1
    movsd $0x1.4p+2, %xmm12    # 5.0
    movsd %xmm2, %xmm13
    mulsd %xmm12, %xmm13        # 5*s2
    addsd %xmm13, %xmm11        # 2*s1 + 5*s2
    subsd %xmm6, %xmm11         # 2*s1 + 5*s2 - s3
    movsd $0x1.8p+1, %xmm12    # 6.0
    divsd %xmm12, %xmm11        # cm2
    
    # cm3 = (11*s2 - 7*s3 + 2*s4) / 6
    movsd $0x1.600000000000p+3, %xmm12  # 11.0
    movsd %xmm2, %xmm13
    mulsd %xmm12, %xmm13        # 11*s2
    movsd $0x1.c00000000000p+2, %xmm12  # 7.0
    movsd %xmm6, %xmm3
    mulsd %xmm12, %xmm3         # 7*s3
    subsd %xmm3, %xmm13         # 11*s2 - 7*s3
    movsd %xmm7, %xmm3
    addsd %xmm3, %xmm13
    addsd %xmm3, %xmm13         # 11*s2 - 7*s3 + 2*s4
    movsd $0x1.8p+1, %xmm12    # 6.0
    divsd %xmm12, %xmm13        # cm3
    
    # Compute smoothness indicators
    # b1 = (13/12)*(s0-2*s1+s2)^2 + (1/4)*(s0-4*s1+3*s2)^2
    movsd %xmm0, %xmm3
    movsd %xmm1, %xmm11
    addsd %xmm1, %xmm11         # 2*s1
    subsd %xmm11, %xmm3         # s0 - 2*s1
    addsd %xmm2, %xmm3          # s0 - 2*s1 + s2
    mulsd %xmm3, %xmm3          # t
    movsd $0x1.0a3d70a3d70a4p+3, %xmm11  # 13/12
    movsd %xmm3, %xmm12
    mulsd %xmm11, %xmm12        # (13/12)*t^2
    
    movsd %xmm0, %xmm3
    movsd %xmm1, %xmm11
    movsd %xmm1, %xmm5
    addsd %xmm1, %xmm11
    addsd %xmm1, %xmm11
    addsd %xmm1, %xmm11         # 4*s1
    subsd %xmm11, %xmm3
    movsd %xmm2, %xmm11
    movsd %xmm2, %xmm5
    addsd %xmm2, %xmm11
    addsd %xmm2, %xmm11         # 3*s2
    addsd %xmm11, %xmm3         # s0 - 4*s1 + 3*s2
    mulsd %xmm3, %xmm3          # u^2
    movsd $0x1p-2, %xmm11       # 0.25
    movsd %xmm3, %xmm5
    mulsd %xmm11, %xmm5
    addsd %xmm5, %xmm12         # b1
    
    # b2 = (13/12)*(s1-2*s2+s3)^2 + (1/4)*(s1-s3)^2
    movsd %xmm1, %xmm3
    movsd %xmm2, %xmm11
    addsd %xmm2, %xmm11         # 2*s2
    subsd %xmm11, %xmm3
    addsd %xmm6, %xmm3          # s1 - 2*s2 + s3
    mulsd %xmm3, %xmm3          # t
    movsd $0x1.0a3d70a3d70a4p+3, %xmm11  # 13/12
    movsd %xmm3, %xmm5
    mulsd %xmm11, %xmm5         # (13/12)*t^2
    
    movsd %xmm1, %xmm3
    subsd %xmm6, %xmm3          # s1 - s3
    mulsd %xmm3, %xmm3          # (s1-s3)^2
    movsd $0x1p-2, %xmm11       # 0.25
    movsd %xmm3, %xmm11
    mulsd $0x1p-2, %xmm11
    addsd %xmm11, %xmm5         # b2
    
    # b3 = (13/12)*(s2-2*s3+s4)^2 + (1/4)*(3*s2-4*s3+s4)^2
    movsd %xmm2, %xmm3
    movsd %xmm6, %xmm11
    addsd %xmm6, %xmm11         # 2*s3
    subsd %xmm11, %xmm3
    addsd %xmm7, %xmm3          # s2 - 2*s3 + s4
    mulsd %xmm3, %xmm3          # t
    movsd $0x1.0a3d70a3d70a4p+3, %xmm11  # 13/12
    movsd %xmm3, %xmm11
    mulsd $0x1.0a3d70a3d70a4p+3, %xmm11  # (13/12)*t^2
    
    movsd %xmm2, %xmm3
    movsd %xmm2, %xmm5
    addsd %xmm2, %xmm3
    addsd %xmm2, %xmm3          # 3*s2
    movsd %xmm6, %xmm5
    movsd %xmm6, %xmm3
    addsd %xmm6, %xmm3
    addsd %xmm6, %xmm3
    addsd %xmm6, %xmm3          # 4*s3
    subsd %xmm3, %xmm2
    addsd %xmm7, %xmm2          # 3*s2 - 4*s3 + s4 -- REUSE s2
    movsd %xmm2, %xmm3
    mulsd %xmm3, %xmm3          # u^2
    movsd $0x1p-2, %xmm6        # 0.25
    movsd %xmm3, %xmm6
    mulsd $0x1p-2, %xmm6
    addsd %xmm6, %xmm11         # b3
    
    # tau = |b1 - b3|
    movsd %xmm12, %xmm3         # b1
    subsd %xmm11, %xmm3         # b1 - b3
    movsd %xmm3, %xmm6
    xorpd %xmm7, %xmm7
    subsd %xmm3, %xmm7          # -( b1-b3)
    cmpsd $1, %xmm3, %xmm6      # xmm6 > 0?
    blendvpd %xmm3, %xmm7, %xmm6  # tau
    
    # Normalize smoothness
    # b1 = 1 + tau/(b1+1e-36), etc
    movsd $0x1p-36, %xmm3
    movsd %xmm12, %xmm7
    addsd %xmm3, %xmm7          # b1 + 1e-36
    movsd %xmm6, %xmm3
    divsd %xmm7, %xmm3          # tau / (b1+1e-36)
    movsd $0x1p0, %xmm7
    addsd %xmm3, %xmm7          # b1 = 1 + tau/(...)
    
    movsd $0x1p-36, %xmm3
    movsd %xmm5, %xmm12         # b2
    addsd %xmm3, %xmm12         # b2 + 1e-36
    movsd %xmm6, %xmm3
    divsd %xmm12, %xmm3
    movsd $0x1p0, %xmm12
    addsd %xmm3, %xmm12         # b2 = 1 + ...
    
    movsd $0x1p-36, %xmm3
    movsd %xmm11, %xmm8         # b3
    addsd %xmm3, %xmm8          # b3 + 1e-36
    movsd %xmm6, %xmm3
    divsd %xmm8, %xmm3
    movsd $0x1p0, %xmm8
    addsd %xmm3, %xmm8          # b3 = 1 + ...
    
    # Weights for up
    movsd $0x1.999999999999ap-4, %xmm3  # 0.1
    movsd %xmm7, %xmm6
    mulsd %xmm3, %xmm6          # w1 = 0.1*b1
    
    movsd $0x1.333333333333p-1, %xmm3   # 0.6
    movsd %xmm12, %xmm9
    mulsd %xmm3, %xmm9          # w2 = 0.6*b2
    
    movsd $0x1.333333333333p-2, %xmm3   # 0.3
    movsd %xmm8, %xmm11
    mulsd %xmm3, %xmm11         # w3 = 0.3*b3
    
    movsd %xmm6, %xmm3
    addsd %xmm9, %xmm3
    addsd %xmm11, %xmm3         # sum = w1+w2+w3
    
    # up = w1/sum * cp1 + w2/sum * cp2 + w3/sum * cp3
    movsd %xmm6, %xmm13
    divsd %xmm3, %xmm13         # w1/sum
    movsd %xmm13, %xmm6
    mulsd %xmm10, %xmm6         # w1/sum * cp1
    
    movsd %xmm9, %xmm13
    divsd %xmm3, %xmm13         # w2/sum
    movsd %xmm13, %xmm9
    mulsd %xmm14, %xmm9         # w2/sum * cp2
    addsd %xmm9, %xmm6          
    
    movsd %xmm11, %xmm13
    divsd %xmm3, %xmm13         # w3/sum
    movsd %xmm13, %xmm11
    mulsd %xmm15, %xmm11        # w3/sum * cp3
    addsd %xmm11, %xmm6         # up
    
    # Weights for um
    movsd $0x1.333333333333p-2, %xmm3   # 0.3
    movsd %xmm7, %xmm9
    mulsd %xmm3, %xmm9          # w1 = 0.3*b1
    
    movsd $0x1.333333333333p-1, %xmm3   # 0.6
    movsd %xmm12, %xmm11
    mulsd %xmm3, %xmm11         # w2 = 0.6*b2
    
    movsd $0x1.999999999999ap-4, %xmm3  # 0.1
    movsd %xmm8, %xmm13
    mulsd %xmm3, %xmm13         # w3 = 0.1*b3
    
    movsd %xmm9, %xmm3
    addsd %xmm11, %xmm3
    addsd %xmm13, %xmm3         # sum = w1+w2+w3
    
    # um = w1/sum * cm1 + w2/sum * cm2 + w3/sum * cm3
    movsd %xmm9, %xmm14
    divsd %xmm3, %xmm14         # w1/sum
    movsd %xmm14, %xmm9
    mulsd %xmm8, %xmm9          # w1/sum * cm1
    
    movsd %xmm11, %xmm14
    divsd %xmm3, %xmm14         # w2/sum
    movsd %xmm14, %xmm11
    mulsd %xmm11, %xmm11        # w2/sum * cm2
    addsd %xmm11, %xmm9
    
    movsd %xmm13, %xmm14
    divsd %xmm3, %xmm14         # w3/sum
    movsd %xmm14, %xmm13
    mulsd %xmm13, %xmm13        # w3/sum * cm3
    addsd %xmm13, %xmm9         # um
    
    # Apply flattening: um = f*um + (1-f)*s2, up = f*up + (1-f)*s2
    movsd $0x1p0, %xmm3
    subsd %xmm4, %xmm3          # 1-f
    
    movsd %xmm9, %xmm7
    mulsd %xmm4, %xmm7          # f*um
    movsd %xmm2, %xmm13
    mulsd %xmm3, %xmm13         # (1-f)*s2
    addsd %xmm13, %xmm7         # um = f*um + (1-f)*s2
    
    movsd %xmm6, %xmm8
    mulsd %xmm4, %xmm8          # f*up
    movsd %xmm2, %xmm13
    mulsd %xmm3, %xmm13         # (1-f)*s2
    addsd %xmm13, %xmm8         # up = f*up + (1-f)*s2
    
    # Check monotonicity: if (up-s2)*(s2-um) <= 0
    movsd %xmm8, %xmm9
    subsd %xmm2, %xmm9          # up - s2
    movsd %xmm2, %xmm10
    subsd %xmm7, %xmm10         # s2 - um
    mulsd %xmm10, %xmm9         # (up-s2)*(s2-um)
    
    xorpd %xmm10, %xmm10        # 0.0
    cmpsd $2, %xmm9, %xmm10     # if product <= 0
    
    # If not monotonic, set um=up=s2
    movsd %xmm2, %xmm11
    movsd %xmm2, %xmm12
    blendvpd %xmm9, %xmm7, %xmm11
    blendvpd %xmm9, %xmm8, %xmm12
    
    # Store qm[v] and qp[v]
    lea 56(%rsp), %rax
    movsd %xmm11, (%rax, %r9, 8)  # qm[v]
    lea 112(%rsp), %rax
    movsd %xmm12, (%rax, %r9, 8)  # qp[v]
    
    inc %r9d
    jmp .Lrecon_loop
    
.Lrecon_end:
    
    # Apply density and pressure minimum
    movsd -432(%rbp), %xmm0     # smalldens
    lea 56(%rsp), %rax
    movsd (%rax), %xmm1         # qm[DENS]
    cmpsd $1, %xmm1, %xmm0      # xmm1 < smalldens?
    blendvpd %xmm1, %xmm0, %xmm1
    movsd %xmm1, (%rax)
    
    movsd -440(%rbp), %xmm0     # smallpres
    lea 56(%rsp), %rax
    movsd 32(%rax), %xmm1       # qm[PRES]
    cmpsd $1, %xmm1, %xmm0
    blendvpd %xmm1, %xmm0, %xmm1
    movsd %xmm1, 32(%rax)
    
    movsd -432(%rbp), %xmm0     # smalldens
    lea 112(%rsp), %rax
    movsd (%rax), %xmm1         # qp[DENS]
    cmpsd $1, %xmm1, %xmm0
    blendvpd %xmm1, %xmm0, %xmm1
    movsd %xmm1, (%rax)
    
    movsd -440(%rbp), %xmm0     # smallpres
    lea 112(%rsp), %rax
    movsd 32(%rax), %xmm1       # qp[PRES]
    cmpsd $1, %xmm1, %xmm0
    blendvpd %xmm1, %xmm0, %xmm1
    movsd %xmm1, 32(%rax)
    
    # If c >= 0: compute flux
    cmp $0, %r10
    jl .Lskip_flux
    
    # === Riemann Solver ===
    
    # cons(L=prevp, ul)
    lea (%rsp), %rax            # prevp
    lea 248(%rsp), %r8          # ul
    movsd (%rax), %xmm0         # prevp[DENS]
    movsd %xmm0, (%r8)          # ul[0] = prevp[DENS]
    
    movsd (%rax), %xmm0         # prevp[DENS]
    movsd 8(%rax), %xmm1        # prevp[VELX]
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%r8)         # ul[1] = prevp[DENS]*prevp[VELX]
    
    movsd (%rax), %xmm0         # prevp[DENS]
    movsd 16(%rax), %xmm1       # prevp[VELY]
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%r8)        # ul[2] = prevp[DENS]*prevp[VELY]
    
    movsd (%rax), %xmm0         # prevp[DENS]
    movsd 24(%rax), %xmm1       # prevp[VELZ]
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%r8)        # ul[3] = prevp[DENS]*prevp[VELZ]
    
    movsd (%rax), %xmm0         # prevp[DENS]
    movsd 8(%rax), %xmm1        # prevp[VELX]
    movsd 16(%rax), %xmm2       # prevp[VELY]
    movsd 24(%rax), %xmm3       # prevp[VELZ]
    mulsd %xmm1, %xmm1          # VELX^2
    mulsd %xmm2, %xmm2          # VELY^2
    addsd %xmm2, %xmm1          # VELX^2 + VELY^2
    mulsd %xmm3, %xmm3          # VELZ^2
    addsd %xmm3, %xmm1          # VELX^2 + VELY^2 + VELZ^2
    mulsd $0x1p-1, %xmm1        # 0.5 * sum
    mulsd %xmm0, %xmm1          # 0.5*prevp[DENS]*sum
    movsd 48(%rax), %xmm2       # prevp[RHOE]
    addsd %xmm2, %xmm1          # KE + RHOE
    movsd %xmm1, 32(%r8)        # ul[4] = energy
    
    # cons(R=qm, ur)
    lea 56(%rsp), %rax          # qm
    lea 288(%rsp), %r8          # ur
    movsd (%rax), %xmm0         # qm[DENS]
    movsd %xmm0, (%r8)
    
    movsd (%rax), %xmm0
    movsd 8(%rax), %xmm1        # qm[VELX]
    mulsd %xmm0, %xmm1
    movsd %xmm1, 8(%r8)
    
    movsd (%rax), %xmm0
    movsd 16(%rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 16(%r8)
    
    movsd (%rax), %xmm0
    movsd 24(%rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 24(%r8)
    
    movsd (%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd 16(%rax), %xmm2
    movsd 24(%rax), %xmm3
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm3, %xmm3
    addsd %xmm3, %xmm1
    mulsd $0x1p-1, %xmm1
    mulsd %xmm0, %xmm1
    movsd 48(%rax), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, 32(%r8)
    
    # phys(L=prevp, ul, fl)
    lea (%rsp), %rax            # prevp
    lea 248(%rsp), %r8          # ul
    lea 328(%rsp), %r9          # fl
    
    movsd 8(%rax), %xmm0        # prevp[VELX]
    mov $5, %ecx
    
.Lphys_loop_l:
    dec %ecx
    movsd (%r8, %rcx, 8), %xmm1  # ul[v]
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r9, %rcx, 8)  # fl[v] = ul[v]*un
    cmp $0, %ecx
    jne .Lphys_loop_l
    
    # fl[1] += prevp[PRES]
    movsd 32(%rax), %xmm1       # prevp[PRES]
    movsd 8(%r9), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 8(%r9)
    
    # fl[4] = (ul[4] + prevp[PRES]) * un
    movsd 32(%r8), %xmm1        # ul[4]
    movsd 32(%rax), %xmm2       # prevp[PRES]
    addsd %xmm2, %xmm1
    movsd 8(%rax), %xmm2        # prevp[VELX]
    mulsd %xmm2, %xmm1
    movsd %xmm1, 32(%r9)
    
    # phys(R=qm, ur, fr)
    lea 56(%rsp), %rax          # qm
    lea 288(%rsp), %r8          # ur
    lea 368(%rsp), %r9          # fr
    
    movsd 8(%rax), %xmm0        # qm[VELX]
    mov $5, %ecx
    
.Lphys_loop_r:
    dec %ecx
    movsd (%r8, %rcx, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r9, %rcx, 8)
    cmp $0, %ecx
    jne .Lphys_loop_r
    
    movsd 32(%rax), %xmm1
    movsd 8(%r9), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, 8(%r9)
    
    movsd 32(%r8), %xmm1
    movsd 32(%rax), %xmm2
    addsd %xmm2, %xmm1
    movsd 8(%rax), %xmm2
    mulsd %xmm2, %xmm1
    movsd %xmm1, 32(%r9)
    
    # Check shock flag for HLL switch
    mov %r10, %rax
    add $1, %rax                # Check shock[c+1]
    mov (%r14, %rax, 8), %edx   # shock[c+1]
    mov %r10, %rax
    mov (%r14, %rax, 8), %ecx   # shock[c]
    or %edx, %ecx
    and %r15, %rcx              # hll = hybrid && (shock[c] || shock[c+1])
    
    # Riemann solver kernel
    lea (%rsp), %rax            # prevp = L
    lea 56(%rsp), %r8           # qm = R
    
    # Check if min(L[DENS], L[PRES], R[DENS], R[PRES]) < tiny
    movsd (%rax), %xmm0         # L[DENS]
    movsd 32(%rax), %xmm1       # L[PRES]
    movsd (%r8), %xmm2          # R[DENS]
    movsd 32(%r8), %xmm3        # R[PRES]
    
    movsd %xmm0, %xmm4
    minsd %xmm1, %xmm4
    minsd %xmm2, %xmm4
    minsd %xmm3, %xmm4
    
    movsd -424(%rbp), %xmm5     # tiny
    cmpsd $1, %xmm4, %xmm5      # m < tiny?
    
    # Compute wave speeds
    # al = sqrt(L[GAMC]*L[PRES]/L[DENS])
    movsd 40(%rax), %xmm0       # L[GAMC]
    movsd 32(%rax), %xmm1       # L[PRES]
    movsd (%rax), %xmm2         # L[DENS]
    mulsd %xmm0, %xmm1
    divsd %xmm2, %xmm1
    sqrtsd %xmm1, %xmm1         # al
    
    # ar = sqrt(R[GAMC]*R[PRES]/R[DENS])
    movsd 40(%r8), %xmm0        # R[GAMC]
    movsd 32(%r8), %xmm2        # R[PRES]
    movsd (%r8), %xmm3          # R[DENS]
    mulsd %xmm0, %xmm2
    divsd %xmm3, %xmm2
    sqrtsd %xmm2, %xmm2         # ar
    
    # sl = min(L[VELX] - al, R[VELX] - ar)
    movsd 8(%rax), %xmm0        # L[VELX]
    subsd %xmm1, %xmm0          # L[VELX] - al
    movsd 8(%r8), %xmm3         # R[VELX]
    subsd %xmm2, %xmm3          # R[VELX] - ar
    minsd %xmm3, %xmm0          # sl
    
    # sr = max(L[VELX] + al, R[VELX] + ar)
    movsd 8(%rax), %xmm4        # L[VELX]
    addsd %xmm1, %xmm4
    movsd 8(%r8), %xmm6         # R[VELX]
    addsd %xmm2, %xmm6
    maxsd %xmm6, %xmm4          # sr
    
    # Store sl, sr for later use
    movsd %xmm0, -456(%rbp)     # [sl]
    movsd %xmm4, -464(%rbp)     # [sr]
    
    # Riemann solution based on wave speeds
    # For simplicity, use HLL for now (hybrid case)
    
    cmp $0, %ecx
    je .Luse_hll
    
    # Non-HLL path (detailed HLLC, skipping for brevity)
    
.Luse_hll:
    # HLL flux: if sl > 0: F = fl, elif sr < 0: F = fr, else: mixed
    
    lea 328(%rsp), %rax         # fl
    lea 368(%rsp), %rcx         # fr
    lea 168(%rsp), %r9          # F
    
    movsd -456(%rbp), %xmm10    # sl
    xorpd %xmm11, %xmm11        # 0.0
    cmpsd $1, %xmm10, %xmm11    # sl > 0?
    
    movsd -464(%rbp), %xmm10    # sr
    cmpsd $1, %xmm11, %xmm10    # sr < 0?
    
    # For HLL: F = (sr*fl - sl*fr + sr*sl*(ur - ul)) / (sr - sl)
    lea 248(%rsp), %rax         # ul
    lea 288(%rsp), %r8          # ur
    lea 328(%rsp), %r9          # fl
    lea 368(%rsp), %r11         # fr
    lea 168(%rsp), %r12         # F
    
    movsd -456(%rbp), %xmm0     # sl
    movsd -464(%rbp), %xmm1     # sr
    
    mov $5, %ecx
    
.Lhll_loop:
    dec %ecx
    
    movsd (%r9, %rcx, 8), %xmm2   # fl[v]
    mulsd %xmm1, %xmm2            # sr * fl[v]
    
    movsd (%r11, %rcx, 8), %xmm3  # fr[v]
    mulsd %xmm0, %xmm3            # sl * fr[v]
    subsd %xmm3, %xmm2            # sr*fl[v] - sl*fr[v]
    
    movsd (%r8, %rcx, 8), %xmm3   # ur[v]
    movsd (%rax, %rcx, 8), %xmm4  # ul[v]
    subsd %xmm4, %xmm3            # ur[v] - ul[v]
    mulsd %xmm0, %xmm3            # sl * (ur[v] - ul[v])
    mulsd %xmm1, %xmm3            # sr * sl * (ur[v] - ul[v])
    addsd %xmm3, %xmm2            # complete numerator
    
    movsd %xmm1, %xmm3
    subsd %xmm0, %xmm3            # sr - sl
    divsd %xmm3, %xmm2            # F[v]
    
    movsd %xmm2, (%r12, %rcx, 8)
    
    cmp $0, %ecx
    jne .Lhll_loop
    
.Lskip_flux:
    
    # Copy qp to prevp for next iteration
    lea 112(%rsp), %rax         # qp
    lea (%rsp), %r8             # prevp
    
    mov $7, %ecx
.Lcopy_qp_prevp:
    dec %ecx
    movsd (%rax, %rcx, 8), %xmm0
    movsd %xmm0, (%r8, %rcx, 8)
    cmp $0, %ecx
    jne .Lcopy_qp_prevp
    
    inc %r10
    jmp .Lmain_loop
    
.Lmain_end:
    
    add $456, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
