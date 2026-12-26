    .text
    .globl spark_riemann
    .type spark_riemann, @function

# Computes F_K into memory at (\dst) using xmm0 and xmm15 as scratch.
.macro FLUX rho, u, v, w, p, E, dst
    vmulsd \u, \rho, %xmm0
    vmovsd %xmm0, (\dst)
    vmulsd \u, %xmm0, %xmm15
    vaddsd \p, %xmm15, %xmm15
    vmovsd %xmm15, 8(\dst)
    vmulsd \v, %xmm0, %xmm15
    vmovsd %xmm15, 16(\dst)
    vmulsd \w, %xmm0, %xmm15
    vmovsd %xmm15, 24(\dst)
    vaddsd \p, \E, %xmm15
    vmulsd \u, %xmm15, %xmm15
    vmovsd %xmm15, 32(\dst)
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
    ucomisd %xmm15, \x
    jb .Lzero
1:
.endm

# HLLE component
.macro HC ul, ur, off
    vmovsd \off(%r9), %xmm5
    vmulsd %xmm13, %xmm5, %xmm5
    vmovsd \off-48(%rsp), %xmm12
    vmulsd %xmm6, %xmm12, %xmm12
    vsubsd %xmm12, %xmm5, %xmm5
    vsubsd \ul, \ur, %xmm12
    vmulsd %xmm0, %xmm12, %xmm12
    vaddsd %xmm12, %xmm5, %xmm5
    vdivsd %xmm15, %xmm5, %xmm5
    vmovsd %xmm5, \off(%r9)
.endm

# HLLC update: Us in xmm12, U_K in \u, F_K already at \off(%r9)
.macro UPD u, off
    vsubsd \u, %xmm12, %xmm0
    vmulsd %xmm6, %xmm0, %xmm0
    vaddsd \off(%r9), %xmm0, %xmm0
    vmovsd %xmm0, \off(%r9)
.endm

spark_riemann:
    lea 1(%rdi), %rdi
    vmovapd %xmm0, %xmm15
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
    vmulsd %xmm12, %xmm13, %xmm13
    vdivsd %xmm8, %xmm13, %xmm13
    vsqrtsd %xmm13, %xmm13, %xmm13
    vsubsd %xmm0, %xmm2, %xmm6
    vsubsd %xmm13, %xmm9, %xmm15
    vminsd %xmm15, %xmm6, %xmm6
    vaddsd %xmm0, %xmm2, %xmm0
    vaddsd %xmm9, %xmm13, %xmm13
    vmaxsd %xmm0, %xmm13, %xmm13
    EN %xmm1, %xmm2, %xmm3, %xmm4, %xmm7
    EN %xmm8, %xmm9, %xmm10, %xmm11, %xmm14
    # mode selection
    test %r8, %r8
    jz .Lhllc
    mov (%rcx), %rax
    or 8(%rcx), %rax
    jz .Lhllc
    # ---- HLLE ----
    vxorpd %xmm0, %xmm0, %xmm0
    ucomisd %xmm0, %xmm6
    ja .Lfl
    ucomisd %xmm13, %xmm0
    ja .Lfr
    FLUX %xmm1, %xmm2, %xmm3, %xmm4, %xmm5, %xmm7, %r9
    lea -48(%rsp), %rax
    FLUX %xmm8, %xmm9, %xmm10, %xmm11, %xmm12, %xmm14, %rax
    vmulsd %xmm6, %xmm13, %xmm0
    vsubsd %xmm6, %xmm13, %xmm15
    vmulsd %xmm3, %xmm1, %xmm3
    vmulsd %xmm4, %xmm1, %xmm4
    vmulsd %xmm2, %xmm1, %xmm2
    vmulsd %xmm10, %xmm8, %xmm10
    vmulsd %xmm11, %xmm8, %xmm11
    vmulsd %xmm9, %xmm8, %xmm9
    HC %xmm1, %xmm8, 0
    HC %xmm2, %xmm9, 8
    HC %xmm3, %xmm10, 16
    HC %xmm4, %xmm11, 24
    HC %xmm7, %xmm14, 32
    jmp .Lnext

.Lhllc:
    vxorpd %xmm0, %xmm0, %xmm0
    ucomisd %xmm0, %xmm6
    jae .Lfl
    vmulsd %xmm9, %xmm8, %xmm0
    vsubsd %xmm9, %xmm13, %xmm15
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, -8(%rsp)
    vmulsd %xmm2, %xmm1, %xmm0
    vsubsd %xmm2, %xmm6, %xmm15
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd -8(%rsp), %xmm15
    vsubsd %xmm0, %xmm15, %xmm15
    vaddsd %xmm5, %xmm15, %xmm15
    vsubsd %xmm12, %xmm15, %xmm15
    vmovsd %xmm15, -8(%rsp)
    vsubsd %xmm9, %xmm13, %xmm0
    vmulsd %xmm0, %xmm8, %xmm0
    vsubsd %xmm2, %xmm6, %xmm15
    vmulsd %xmm15, %xmm1, %xmm15
    vsubsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, -16(%rsp)
    vmovsd -8(%rsp), %xmm0
    vdivsd -16(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, -8(%rsp)
    vsubsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vaddsd %xmm5, %xmm0, %xmm0
    vmovsd %xmm0, -16(%rsp)
    vmovsd -8(%rsp), %xmm15
    vxorpd %xmm0, %xmm0, %xmm0
    ucomisd %xmm0, %xmm15
    jae .Lk
    ucomisd %xmm0, %xmm13
    jb .Lfr
    vmovapd %xmm8, %xmm1
    vmovapd %xmm9, %xmm2
    vmovapd %xmm10, %xmm3
    vmovapd %xmm11, %xmm4
    vmovapd %xmm12, %xmm5
    vmovapd %xmm14, %xmm7
    vmovapd %xmm13, %xmm6
.Lk:
    FLUX %xmm1, %xmm2, %xmm3, %xmm4, %xmm5, %xmm7, %r9
    vmovsd -8(%rsp), %xmm8
    vmovsd -16(%rsp), %xmm9
    vsubsd %xmm8, %xmm6, %xmm10
    vsubsd %xmm2, %xmm6, %xmm11
    vmulsd %xmm11, %xmm1, %xmm12
    vdivsd %xmm10, %xmm12, %xmm12
    UPD %xmm1, 0
    vmulsd %xmm8, %xmm12, %xmm12
    vmulsd %xmm2, %xmm1, %xmm13
    UPD %xmm13, 8
    vmulsd %xmm3, %xmm1, %xmm13
    vmulsd %xmm11, %xmm13, %xmm12
    vdivsd %xmm10, %xmm12, %xmm12
    UPD %xmm13, 16
    vmulsd %xmm4, %xmm1, %xmm13
    vmulsd %xmm11, %xmm13, %xmm12
    vdivsd %xmm10, %xmm12, %xmm12
    UPD %xmm13, 24
    vmulsd %xmm11, %xmm7, %xmm12
    vdivsd %xmm10, %xmm12, %xmm12
    vmulsd %xmm8, %xmm9, %xmm13
    vmulsd %xmm2, %xmm5, %xmm14
    vsubsd %xmm14, %xmm13, %xmm13
    vdivsd %xmm10, %xmm13, %xmm13
    vaddsd %xmm13, %xmm12, %xmm12
    UPD %xmm7, 32
    jmp .Lnext

.Lfl:
    FLUX %xmm1, %xmm2, %xmm3, %xmm4, %xmm5, %xmm7, %r9
    jmp .Lnext
.Lfr:
    FLUX %xmm8, %xmm9, %xmm10, %xmm11, %xmm12, %xmm14, %r9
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
    vzeroupper
    ret
    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
half:
    .double 0.5
    .section .note.GNU-stack,"",@progbits
