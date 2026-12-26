    .text
    .globl spark_riemann
    .type spark_riemann, @function

    .equ SLo, 8
    .equ SRo, 16
    .equ FLo, 48
    .equ FRo, 96
    .equ ULo, 144
    .equ URo, 192

.macro CHK mem
    vmovsd  \mem, %xmm1
    vcmpltsd %xmm0, %xmm1, %xmm2
    vcmpltsd %xmm1, %xmm15, %xmm3
    vandpd  %xmm3, %xmm2, %xmm2
    vorpd   %xmm2, %xmm4, %xmm4
.endm

.macro ENERGY rho,u,v,w,re
    vmulsd  \u, \u, %xmm0
    vmulsd  \v, \v, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    vmulsd  \w, \w, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0
    vmovsd  .Lhalf(%rip), %xmm6
    vmulsd  \rho, %xmm6, %xmm6
    vmulsd  %xmm0, %xmm6, %xmm0
    vaddsd  \re, %xmm0, \re
.endm

.macro FU rho,u,v,w,p,E,F,U
    vmulsd  \u, \rho, %xmm0
    vmovsd  %xmm0, \F(%rsp)
    vmovsd  %xmm0, \U+8(%rsp)
    vmulsd  \u, %xmm0, %xmm6
    vaddsd  \p, %xmm6, %xmm6
    vmovsd  %xmm6, \F+8(%rsp)
    vmulsd  \v, %xmm0, %xmm6
    vmovsd  %xmm6, \F+16(%rsp)
    vmulsd  \w, %xmm0, %xmm6
    vmovsd  %xmm6, \F+24(%rsp)
    vaddsd  \p, \E, %xmm6
    vmulsd  \u, %xmm6, %xmm6
    vmovsd  %xmm6, \F+32(%rsp)
    vmovsd  \rho, \U(%rsp)
    vmulsd  \v, \rho, %xmm6
    vmovsd  %xmm6, \U+16(%rsp)
    vmulsd  \w, \rho, %xmm6
    vmovsd  %xmm6, \U+24(%rsp)
    vmovsd  \E, \U+32(%rsp)
.endm

.macro FIN k, reg
    vsubsd  96+8*\k(%r10), \reg, \reg
    vmulsd  %xmm13, \reg, \reg
    vaddsd  8*\k(%r10), \reg, \reg
    vmovsd  \reg, 8*\k(%r9)
.endm

spark_riemann:
    sub     $248, %rsp
    vmovsd  %xmm0, 0(%rsp)
    lea     56(%rsi), %rsi
    lea     1(%rdi), %rax
.Lloop:
    vmovsd  0(%rsp), %xmm0
    vxorpd  %xmm15, %xmm15, %xmm15
    vxorpd  %xmm4, %xmm4, %xmm4
    CHK     0(%rdx)
    CHK     32(%rdx)
    CHK     0(%rsi)
    CHK     32(%rsi)
    vmovq   %xmm4, %r10
    test    %r10, %r10
    jnz     .Lzero

    vmovsd  0(%rdx), %xmm1
    vmovsd  8(%rdx), %xmm2
    vmovsd  16(%rdx), %xmm3
    vmovsd  24(%rdx), %xmm4
    vmovsd  32(%rdx), %xmm5
    vmovsd  40(%rdx), %xmm6
    vmovsd  48(%rdx), %xmm7
    vmovsd  0(%rsi), %xmm8
    vmovsd  8(%rsi), %xmm9
    vmovsd  16(%rsi), %xmm10
    vmovsd  24(%rsi), %xmm11
    vmovsd  32(%rsi), %xmm12
    vmovsd  40(%rsi), %xmm13
    vmovsd  48(%rsi), %xmm14

    vmulsd  %xmm5, %xmm6, %xmm6
    vdivsd  %xmm1, %xmm6, %xmm6
    vsqrtsd %xmm6, %xmm6, %xmm6
    vmulsd  %xmm12, %xmm13, %xmm13
    vdivsd  %xmm8, %xmm13, %xmm13
    vsqrtsd %xmm13, %xmm13, %xmm13

    vsubsd  %xmm6, %xmm2, %xmm0
    vsubsd  %xmm13, %xmm9, %xmm15
    vminsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, SLo(%rsp)
    vaddsd  %xmm6, %xmm2, %xmm0
    vaddsd  %xmm13, %xmm9, %xmm15
    vmaxsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, SRo(%rsp)

    ENERGY  %xmm1, %xmm2, %xmm3, %xmm4, %xmm7
    ENERGY  %xmm8, %xmm9, %xmm10, %xmm11, %xmm14
    FU      %xmm1, %xmm2, %xmm3, %xmm4, %xmm5, %xmm7, FLo, ULo
    FU      %xmm8, %xmm9, %xmm10, %xmm11, %xmm12, %xmm14, FRo, URo

    vmovsd  SLo(%rsp), %xmm0
    vmovsd  SRo(%rsp), %xmm15
    vxorpd  %xmm1, %xmm1, %xmm1

    test    %r8, %r8
    jz      .Lhllc
    mov     0(%rcx), %r10
    or      8(%rcx), %r10
    jz      .Lhllc

    # HLLE
    vucomisd %xmm1, %xmm0
    ja      .LcopyL
    vucomisd %xmm1, %xmm15
    jb      .LcopyR
    vmulsd  %xmm0, %xmm15, %xmm13
    vsubsd  %xmm0, %xmm15, %xmm12
    xor     %r10d, %r10d
.Lhlle_loop:
    vmulsd  FLo(%rsp,%r10), %xmm15, %xmm1
    vmulsd  FRo(%rsp,%r10), %xmm0, %xmm2
    vsubsd  %xmm2, %xmm1, %xmm1
    vmovsd  URo(%rsp,%r10), %xmm2
    vsubsd  ULo(%rsp,%r10), %xmm2, %xmm2
    vmulsd  %xmm13, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vdivsd  %xmm12, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9,%r10)
    add     $8, %r10
    cmp     $40, %r10
    jb      .Lhlle_loop
    jmp     .Lnext

.Lhllc:
    vucomisd %xmm1, %xmm0
    jae     .LcopyL
    vmovsd  0(%rdx), %xmm1
    vmovsd  8(%rdx), %xmm2
    vmovsd  32(%rdx), %xmm3
    vmovsd  0(%rsi), %xmm4
    vmovsd  8(%rsi), %xmm5
    vmovsd  32(%rsi), %xmm6
    vsubsd  %xmm2, %xmm0, %xmm7       # SL-uL
    vsubsd  %xmm5, %xmm15, %xmm8      # SR-uR
    vmulsd  %xmm5, %xmm4, %xmm9
    vmulsd  %xmm8, %xmm9, %xmm9
    vmulsd  %xmm2, %xmm1, %xmm10
    vmulsd  %xmm7, %xmm10, %xmm10
    vsubsd  %xmm10, %xmm9, %xmm9
    vaddsd  %xmm3, %xmm9, %xmm9
    vsubsd  %xmm6, %xmm9, %xmm9
    vmulsd  %xmm8, %xmm4, %xmm10
    vmulsd  %xmm7, %xmm1, %xmm11
    vsubsd  %xmm11, %xmm10, %xmm10
    vdivsd  %xmm10, %xmm9, %xmm9      # qs
    vmulsd  %xmm7, %xmm1, %xmm11
    vsubsd  %xmm2, %xmm9, %xmm12
    vmulsd  %xmm12, %xmm11, %xmm11
    vaddsd  %xmm3, %xmm11, %xmm11     # ps
    vxorpd  %xmm12, %xmm12, %xmm12
    vucomisd %xmm12, %xmm9
    jae     .LuseL
    vucomisd %xmm12, %xmm15
    jb      .LcopyR
    vmovapd %xmm15, %xmm13
    lea     FRo(%rsp), %r10
    mov     %rsi, %r11
    jmp     .Lcommon
.LuseL:
    vmovapd %xmm0, %xmm13
    lea     FLo(%rsp), %r10
    mov     %rdx, %r11
.Lcommon:
    vmovsd  0(%r11), %xmm1
    vmovsd  8(%r11), %xmm2
    vmovsd  16(%r11), %xmm3
    vmovsd  24(%r11), %xmm4
    vmovsd  32(%r11), %xmm5
    vmovsd  128(%r10), %xmm6
    vsubsd  %xmm9, %xmm13, %xmm7      # d
    vsubsd  %xmm2, %xmm13, %xmm8      # sm
    vmulsd  %xmm8, %xmm1, %xmm10
    vdivsd  %xmm7, %xmm10, %xmm10     # a
    vmovapd %xmm10, %xmm12
    FIN     0, %xmm12
    vmulsd  %xmm9, %xmm10, %xmm12
    FIN     1, %xmm12
    vmulsd  %xmm3, %xmm1, %xmm12
    vmulsd  %xmm8, %xmm12, %xmm12
    vdivsd  %xmm7, %xmm12, %xmm12
    FIN     2, %xmm12
    vmulsd  %xmm4, %xmm1, %xmm12
    vmulsd  %xmm8, %xmm12, %xmm12
    vdivsd  %xmm7, %xmm12, %xmm12
    FIN     3, %xmm12
    vmulsd  %xmm8, %xmm6, %xmm12
    vdivsd  %xmm7, %xmm12, %xmm12
    vmulsd  %xmm9, %xmm11, %xmm14
    vmulsd  %xmm2, %xmm5, %xmm15
    vsubsd  %xmm15, %xmm14, %xmm14
    vdivsd  %xmm7, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm12, %xmm12
    FIN     4, %xmm12
    jmp     .Lnext

.LcopyL:
    lea     FLo(%rsp), %r11
    jmp     .Lcopy
.LcopyR:
    lea     FRo(%rsp), %r11
.Lcopy:
    vmovsd  0(%r11), %xmm1
    vmovsd  %xmm1, 0(%r9)
    vmovsd  8(%r11), %xmm1
    vmovsd  %xmm1, 8(%r9)
    vmovsd  16(%r11), %xmm1
    vmovsd  %xmm1, 16(%r9)
    vmovsd  24(%r11), %xmm1
    vmovsd  %xmm1, 24(%r9)
    vmovsd  32(%r11), %xmm1
    vmovsd  %xmm1, 32(%r9)
    jmp     .Lnext

.Lzero:
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, 0(%r9)
    vmovsd  %xmm1, 8(%r9)
    vmovsd  %xmm1, 16(%r9)
    vmovsd  %xmm1, 24(%r9)
    vmovsd  %xmm1, 32(%r9)

.Lnext:
    add     $56, %rsi
    add     $56, %rdx
    add     $8, %rcx
    add     $40, %r9
    dec     %rax
    jnz     .Lloop
    vzeroupper
    add     $248, %rsp
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
    .section .note.GNU-stack,"",@progbits
