    .text
    .globl spark_riemann
    .type spark_riemann, @function

# scratch block layout (stride 96): U[5] @0, F[5] @40, u @80, p @88
# left block at rsp+0, right block at rsp+96
# args: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux

.macro CHK off, ptr
    vmovsd  \off(\ptr), %xmm1
    vcmpltsd %xmm13, %xmm1, %xmm2
    vcmpltsd %xmm1, %xmm12, %xmm3
    vandpd  %xmm3, %xmm2, %xmm2
    vmovmskpd %xmm2, %eax
    test    $1, %eax
    jnz     .Lzero
.endm

.macro SIDE ptr, base
    vmovsd  0(\ptr), %xmm1
    vmovsd  8(\ptr), %xmm2
    vmovsd  16(\ptr), %xmm3
    vmovsd  24(\ptr), %xmm4
    vmovsd  32(\ptr), %xmm5
    vmovsd  40(\ptr), %xmm6
    vmovsd  48(\ptr), %xmm7
    vmulsd  %xmm5, %xmm6, %xmm8
    vdivsd  %xmm1, %xmm8, %xmm8
    vsqrtsd %xmm8, %xmm8, %xmm8
    vmulsd  %xmm2, %xmm2, %xmm9
    vmulsd  %xmm3, %xmm3, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  %xmm4, %xmm4, %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmulsd  .Lhalf(%rip), %xmm1, %xmm10
    vmulsd  %xmm9, %xmm10, %xmm9
    vaddsd  %xmm7, %xmm9, %xmm9
    vmovsd  %xmm1, \base+0(%rsp)
    vmovsd  %xmm9, \base+32(%rsp)
    vmovsd  %xmm2, \base+80(%rsp)
    vmovsd  %xmm5, \base+88(%rsp)
    vmulsd  %xmm2, %xmm1, %xmm10
    vmovsd  %xmm10, \base+8(%rsp)
    vmovsd  %xmm10, \base+40(%rsp)
    vmulsd  %xmm3, %xmm1, %xmm11
    vmovsd  %xmm11, \base+16(%rsp)
    vmulsd  %xmm4, %xmm1, %xmm11
    vmovsd  %xmm11, \base+24(%rsp)
    vmulsd  %xmm2, %xmm10, %xmm11
    vaddsd  %xmm5, %xmm11, %xmm11
    vmovsd  %xmm11, \base+48(%rsp)
    vmulsd  %xmm3, %xmm10, %xmm11
    vmovsd  %xmm11, \base+56(%rsp)
    vmulsd  %xmm4, %xmm10, %xmm11
    vmovsd  %xmm11, \base+64(%rsp)
    vaddsd  %xmm5, %xmm9, %xmm11
    vmulsd  %xmm2, %xmm11, %xmm11
    vmovsd  %xmm11, \base+72(%rsp)
    vsubsd  %xmm8, %xmm2, %xmm10
    vaddsd  %xmm8, %xmm2, %xmm11
.endm

.macro OUT k
    vsubsd  \k*8(%rsp,%r10), %xmm10, %xmm11
    vmulsd  %xmm6, %xmm11, %xmm11
    vaddsd  40+\k*8(%rsp,%r10), %xmm11, %xmm11
    vmovsd  %xmm11, \k*8(%r9)
.endm

spark_riemann:
    sub     $192, %rsp
    lea     1(%rdi), %r11
    add     $56, %rsi              # qm + 56 (cell 0 left face)
    vmovapd %xmm0, %xmm13
    vxorpd  %xmm12, %xmm12, %xmm12
.Lloop:
    CHK 0, %rdx
    CHK 32, %rdx
    CHK 0, %rsi
    CHK 32, %rsi
    SIDE %rdx, 0
    vmovapd %xmm10, %xmm14
    vmovapd %xmm11, %xmm15
    SIDE %rsi, 96
    vminsd  %xmm10, %xmm14, %xmm14
    vmaxsd  %xmm11, %xmm15, %xmm15

    test    %r8, %r8
    jz      .Lhllc
    mov     (%rcx), %r10
    or      8(%rcx), %r10
    test    %r10, %r10
    jz      .Lhllc

    # HLLE
    vucomisd %xmm12, %xmm14
    ja      .LcopyL
    vucomisd %xmm12, %xmm15
    jb      .LcopyR
    vmulsd  %xmm14, %xmm15, %xmm4      # SR*SL
    vsubsd  %xmm14, %xmm15, %xmm5      # den
    xor     %r10d, %r10d
.Lhl:
    vmovsd  40(%rsp,%r10), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  136(%rsp,%r10), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  96(%rsp,%r10), %xmm2
    vsubsd  0(%rsp,%r10), %xmm2, %xmm2
    vmulsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%r10)
    add     $8, %r10
    cmp     $40, %r10
    jne     .Lhl
    jmp     .Lnext

.Lhllc:
    vucomisd %xmm12, %xmm14
    jae     .LcopyL
    vmovsd  80(%rsp), %xmm0            # uL
    vmovsd  176(%rsp), %xmm1           # uR
    vsubsd  %xmm0, %xmm14, %xmm2       # SL-uL
    vsubsd  %xmm1, %xmm15, %xmm3       # SR-uR
    vmulsd  8(%rsp), %xmm2, %xmm4      # t2
    vmulsd  104(%rsp), %xmm3, %xmm5    # t1
    vmulsd  0(%rsp), %xmm2, %xmm2      # a
    vmulsd  96(%rsp), %xmm3, %xmm3     # b
    vsubsd  %xmm4, %xmm5, %xmm5
    vaddsd  88(%rsp), %xmm5, %xmm5
    vsubsd  184(%rsp), %xmm5, %xmm5    # num
    vsubsd  %xmm2, %xmm3, %xmm3        # den
    vdivsd  %xmm3, %xmm5, %xmm4        # qs
    vsubsd  %xmm0, %xmm4, %xmm5        # qs-uL
    vmulsd  %xmm5, %xmm2, %xmm5
    vaddsd  88(%rsp), %xmm5, %xmm5     # ps
    vucomisd %xmm12, %xmm4
    jae     .LuseL
    vucomisd %xmm12, %xmm15
    jb      .LcopyR
    vmovapd %xmm15, %xmm6
    mov     $96, %r10d
    jmp     .Lstar
.LuseL:
    vmovapd %xmm14, %xmm6
    xor     %r10d, %r10d
.Lstar:
    vmovsd  80(%rsp,%r10), %xmm2
    vsubsd  %xmm2, %xmm6, %xmm7
    vsubsd  %xmm4, %xmm6, %xmm8
    vdivsd  %xmm8, %xmm7, %xmm7        # r
    vmovsd  0(%rsp,%r10), %xmm9
    vmulsd  %xmm7, %xmm9, %xmm10
    OUT 0
    vmulsd  %xmm4, %xmm10, %xmm10
    OUT 1
    vmulsd  16(%rsp,%r10), %xmm7, %xmm10
    OUT 2
    vmulsd  24(%rsp,%r10), %xmm7, %xmm10
    OUT 3
    vmulsd  32(%rsp,%r10), %xmm7, %xmm10
    vmulsd  %xmm4, %xmm5, %xmm11
    vmovsd  88(%rsp,%r10), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vsubsd  %xmm3, %xmm11, %xmm11
    vdivsd  %xmm8, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    OUT 4
    jmp     .Lnext

.LcopyL:
    xor     %r10d, %r10d
    jmp     .Lcopy
.LcopyR:
    mov     $96, %r10d
.Lcopy:
    vmovsd  40(%rsp,%r10), %xmm0
    vmovsd  %xmm0, 0(%r9)
    vmovsd  48(%rsp,%r10), %xmm0
    vmovsd  %xmm0, 8(%r9)
    vmovsd  56(%rsp,%r10), %xmm0
    vmovsd  %xmm0, 16(%r9)
    vmovsd  64(%rsp,%r10), %xmm0
    vmovsd  %xmm0, 24(%r9)
    vmovsd  72(%rsp,%r10), %xmm0
    vmovsd  %xmm0, 32(%r9)
    jmp     .Lnext

.Lzero:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, 0(%r9)
    vmovsd  %xmm0, 8(%r9)
    vmovsd  %xmm0, 16(%r9)
    vmovsd  %xmm0, 24(%r9)
    vmovsd  %xmm0, 32(%r9)

.Lnext:
    add     $56, %rdx
    add     $56, %rsi
    add     $8, %rcx
    add     $40, %r9
    dec     %r11
    jnz     .Lloop
    add     $192, %rsp
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
    .section .note.GNU-stack,"",@progbits
