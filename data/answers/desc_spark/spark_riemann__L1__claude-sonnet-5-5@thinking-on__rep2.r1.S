    .text
    .globl spark_riemann
    .type spark_riemann, @function

# Stack layout: 0 tiny; FL 8; FR 48; UL 88; UR 128

# F_K -> off(%rsp)
.macro FLUX rho, u, v, w, p, E, off
    vmulsd \u, \rho, %xmm0
    vmovsd %xmm0, \off(%rsp)
    vmulsd \u, %xmm0, %xmm15
    vaddsd \p, %xmm15, %xmm15
    vmovsd %xmm15, \off+8(%rsp)
    vmulsd \v, %xmm0, %xmm15
    vmovsd %xmm15, \off+16(%rsp)
    vmulsd \w, %xmm0, %xmm15
    vmovsd %xmm15, \off+24(%rsp)
    vaddsd \p, \E, %xmm15
    vmulsd \u, %xmm15, %xmm15
    vmovsd %xmm15, \off+32(%rsp)
.endm

# U_K -> off(%rsp)
.macro UST rho, u, v, w, E, off
    vmovsd \rho, \off(%rsp)
    vmulsd \u, \rho, %xmm0
    vmovsd %xmm0, \off+8(%rsp)
    vmulsd \v, \rho, %xmm0
    vmovsd %xmm0, \off+16(%rsp)
    vmulsd \w, \rho, %xmm0
    vmovsd %xmm0, \off+24(%rsp)
    vmovsd \E, \off+32(%rsp)
.endm

# re <- 0.5*rho*(u^2+v^2+w^2) + re
.macro EN rho, u, v, w, re
    vmulsd \u, \u, %xmm0
    vmulsd \v, \v, %xmm15
    vaddsd %xmm15, %xmm0, %xmm0
    vmulsd \w, \w, %xmm15
    vaddsd %xmm15, %xmm0, %xmm0
    vmulsd half(%rip), \rho, %xmm15
    vmulsd %xmm0, %xmm15, %xmm0
    vaddsd \re, %xmm0, \re
.endm

.macro TINYCHK x
    ucomisd %xmm0, \x
    jbe 1f
    ucomisd (%rsp), \x
    jb .Lzero
1:
.endm

.macro HC k
    vmovsd 8+\k(%rsp), %xmm1
    vmulsd %xmm13, %xmm1, %xmm1
    vmovsd 48+\k(%rsp), %xmm2
    vmulsd %xmm6, %xmm2, %xmm2
    vsubsd %xmm2, %xmm1, %xmm1
    vmovsd 128+\k(%rsp), %xmm2
    vsubsd 88+\k(%rsp), %xmm2, %xmm2
    vmulsd %xmm14, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vdivsd %xmm15, %xmm1, %xmm1
    vmovsd %xmm1, \k(%r9)
.endm

.macro CP k, base
    vmovsd \base+\k(%rsp), %xmm0
    vmovsd %xmm0, \k(%r9)
.endm

.macro FIN k
    vsubsd 80+\k(%rax), %xmm0, %xmm0
    vmulsd %xmm6, %xmm0, %xmm0
    vaddsd \k(%rax), %xmm0, %xmm0
    vmovsd %xmm0, \k(%r9)
.endm

spark_riemann:
    sub $192, %rsp
    vmovsd %xmm0, (%rsp)
    lea 1(%rdi), %rdi
    add $56, %rsi
.Lloop:
    vmovsd (%rdx), %xmm1
    vmovsd 8(%rdx), %xmm2
    vmovsd 16(%rdx), %xmm3
    vmovsd 24(%rdx), %xmm4
    vmovsd 32(%rdx), %xmm5
    vmovsd 40(%rdx), %xmm6
    vmovsd 48(%rdx), %xmm7
    vmovsd (%rsi), %xmm8
    vmovsd 8(%rsi), %xmm9
    vmovsd 16(%rsi), %xmm10
    vmovsd 24(%rsi), %xmm11
    vmovsd 32(%rsi), %xmm12
    vmovsd 40(%rsi), %xmm13
    vmovsd 48(%rsi), %xmm14
    vxorpd %xmm0, %xmm0, %xmm0
    TINYCHK %xmm1
    TINYCHK %xmm8
    TINYCHK %xmm5
    TINYCHK %xmm12
    # sound speeds
    vmulsd %xmm5, %xmm6, %xmm0
    vdivsd %xmm1, %xmm0, %xmm0
    vsqrtsd %xmm0, %xmm0, %xmm0
    vmulsd %xmm12, %xmm13, %xmm15
    vdivsd %xmm8, %xmm15, %xmm15
    vsqrtsd %xmm15, %xmm15, %xmm15
    vsubsd %xmm0, %xmm2, %xmm6
    vsubsd %xmm15, %xmm9, %xmm13
    vminsd %xmm13, %xmm6, %xmm6
    vaddsd %xmm0, %xmm2, %xmm0
    vaddsd %xmm15, %xmm9, %xmm15
    vmaxsd %xmm15, %xmm0, %xmm13
    EN %xmm1, %xmm2, %xmm3, %xmm4, %xmm7
    EN %xmm8, %xmm9, %xmm10, %xmm11, %xmm14
    FLUX %xmm1, %xmm2, %xmm3, %xmm4, %xmm5, %xmm7, 8
    FLUX %xmm8, %xmm9, %xmm10, %xmm11, %xmm12, %xmm14, 48
    UST %xmm1, %xmm2, %xmm3, %xmm4, %xmm7, 88
    UST %xmm8, %xmm9, %xmm10, %xmm11, %xmm14, 128
    vxorpd %xmm0, %xmm0, %xmm0
    test %r8, %r8
    jz .Lhllc
    mov (%rcx), %rax
    or 8(%rcx), %rax
    jz .Lhllc
    # ---- HLLE ----
    ucomisd %xmm0, %xmm6
    ja .Lfl
    ucomisd %xmm13, %xmm0
    ja .Lfr
    vmulsd %xmm6, %xmm13, %xmm14
    vsubsd %xmm6, %xmm13, %xmm15
    HC 0
    HC 8
    HC 16
    HC 24
    HC 32
    jmp .Lnext

.Lhllc:
    ucomisd %xmm0, %xmm6
    jae .Lfl
    vsubsd %xmm2, %xmm6, %xmm0
    vmulsd %xmm1, %xmm0, %xmm0          # aL
    vsubsd %xmm9, %xmm13, %xmm15
    vmulsd %xmm8, %xmm15, %xmm15        # aR
    vmulsd %xmm9, %xmm15, %xmm3         # aR*uR
    vmulsd %xmm2, %xmm0, %xmm4          # aL*uL
    vsubsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm5, %xmm3, %xmm3
    vsubsd %xmm12, %xmm3, %xmm3         # num
    vsubsd %xmm0, %xmm15, %xmm15        # den
    vdivsd %xmm15, %xmm3, %xmm3         # qs
    vsubsd %xmm2, %xmm3, %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vaddsd %xmm5, %xmm4, %xmm4          # ps
    vxorpd %xmm0, %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    jae .LuseL
    ucomisd %xmm0, %xmm13
    jb .Lfr
    vmovapd %xmm13, %xmm6
    vmovapd %xmm9, %xmm2
    vmovapd %xmm12, %xmm5
    lea 48(%rsp), %rax
    jmp .Lk
.LuseL:
    lea 8(%rsp), %rax
.Lk:
    vsubsd %xmm3, %xmm6, %xmm10         # d
    vsubsd %xmm2, %xmm6, %xmm11         # S-u
    vmovsd 80(%rax), %xmm15
    vmulsd %xmm11, %xmm15, %xmm0
    vdivsd %xmm10, %xmm0, %xmm0
    vmovapd %xmm0, %xmm1
    FIN 0
    vmulsd %xmm3, %xmm1, %xmm0
    FIN 8
    vmovsd 96(%rax), %xmm15
    vmulsd %xmm11, %xmm15, %xmm0
    vdivsd %xmm10, %xmm0, %xmm0
    FIN 16
    vmovsd 104(%rax), %xmm15
    vmulsd %xmm11, %xmm15, %xmm0
    vdivsd %xmm10, %xmm0, %xmm0
    FIN 24
    vmovsd 112(%rax), %xmm0
    vmulsd %xmm11, %xmm0, %xmm0
    vdivsd %xmm10, %xmm0, %xmm0
    vmulsd %xmm3, %xmm4, %xmm15
    vmulsd %xmm2, %xmm5, %xmm1
    vsubsd %xmm1, %xmm15, %xmm15
    vdivsd %xmm10, %xmm15, %xmm15
    vaddsd %xmm15, %xmm0, %xmm0
    FIN 32
    jmp .Lnext

.Lfl:
    CP 0, 8
    CP 8, 8
    CP 16, 8
    CP 24, 8
    CP 32, 8
    jmp .Lnext
.Lfr:
    CP 0, 48
    CP 8, 48
    CP 16, 48
    CP 24, 48
    CP 32, 48
    jmp .Lnext

.Lzero:
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r9)
    vmovsd %xmm0, 8(%r9)
    vmovsd %xmm0, 16(%r9)
    vmovsd %xmm0, 24(%r9)
    vmovsd %xmm0, 32(%r9)
.Lnext:
    add $56, %rsi
    add $56, %rdx
    add $8, %rcx
    add $40, %r9
    dec %rdi
    jnz .Lloop
    add $192, %rsp
    ret
    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
half:
    .double 0.5
    .section .note.GNU-stack,"",@progbits
