    .text
    .globl spark_faceflux
    .type spark_faceflux, @function

# Frame layout (relative to rsp):
#   0..111   bufA : left[7] (0..55), right[7] (56..111) of cell f-1
#   112..223 bufB : left[7] (112..167), right[7] (168..223) of cell f
#   224 flat, 232 1-flat, 240 tiny, 248 smalldens, 256 smallpres, 264 cvisc
#   272 UL[5], 312 UR[5], 352 FL[5], 392 FR[5], 432 F[5]

.macro WEIGHTS d1, d2, d3
    vmulsd \d1(%rip),%xmm6,%xmm12
    vmulsd \d2(%rip),%xmm7,%xmm13
    vmulsd \d3(%rip),%xmm8,%xmm14
    vaddsd %xmm13,%xmm12,%xmm5
    vaddsd %xmm14,%xmm5,%xmm5
    vdivsd %xmm5,%xmm12,%xmm12
    vdivsd %xmm5,%xmm13,%xmm13
    vdivsd %xmm5,%xmm14,%xmm14
.endm

# input: rax = cell address, r10 = output buffer (14 doubles)
.macro RECON
    vmovsd k_085(%rip),%xmm15
    vsubsd k_075(%rip),%xmm15,%xmm15
    vmovsd k_one(%rip),%xmm10
    lea -56(%rax),%r9
    mov $3,%ecx
1:
    vmovsd 88(%r9),%xmm4
    vsubsd -24(%r9),%xmm4,%xmm4
    vandpd k_abs(%rip),%xmm4,%xmm4
    vmovsd 144(%r9),%xmm5
    vsubsd -80(%r9),%xmm5,%xmm5
    vandpd k_abs(%rip),%xmm5,%xmm5
    vmaxsd k_1e99(%rip),%xmm5,%xmm5
    vdivsd %xmm5,%xmm4,%xmm6
    vmovsd 40(%r9),%xmm7
    vmulsd 32(%r9),%xmm7,%xmm7
    vdivsd %xmm7,%xmm4,%xmm7
    vmovsd k_085(%rip),%xmm5
    vsubsd %xmm6,%xmm5,%xmm5
    vdivsd %xmm15,%xmm5,%xmm5
    vminsd k_one(%rip),%xmm5,%xmm5
    vmaxsd k_zero(%rip),%xmm5,%xmm5
    vmovsd k_075(%rip),%xmm8
    vsubsd %xmm7,%xmm8,%xmm8
    vdivsd k_half(%rip),%xmm8,%xmm8
    vminsd k_one(%rip),%xmm8,%xmm8
    vmaxsd %xmm8,%xmm5,%xmm8
    vmovsd 64(%r9),%xmm9
    vcmpltsd -48(%r9),%xmm9,%xmm9
    vmovsd k_one(%rip),%xmm11
    vblendvpd %xmm9,%xmm8,%xmm11,%xmm8
    vminsd %xmm8,%xmm10,%xmm10
    add $56,%r9
    dec %ecx
    jnz 1b
    vmovsd %xmm10,224(%rsp)
    vmovsd k_one(%rip),%xmm5
    vsubsd %xmm10,%xmm5,%xmm5
    vmovsd %xmm5,232(%rsp)
    vmovsd k_13(%rip),%xmm15
    vdivsd k_12(%rip),%xmm15,%xmm15
    xor %ecx,%ecx
2:
    lea (%rax,%rcx),%r9
    vmovsd -112(%r9),%xmm0
    vmovsd -56(%r9),%xmm1
    vmovsd (%r9),%xmm2
    vmovsd 56(%r9),%xmm3
    vmovsd 112(%r9),%xmm4
    # b1
    vaddsd %xmm1,%xmm1,%xmm5
    vsubsd %xmm5,%xmm0,%xmm6
    vaddsd %xmm2,%xmm6,%xmm6
    vmulsd %xmm6,%xmm6,%xmm6
    vmulsd %xmm15,%xmm6,%xmm6
    vmulsd k_four(%rip),%xmm1,%xmm7
    vsubsd %xmm7,%xmm0,%xmm7
    vmulsd k_three(%rip),%xmm2,%xmm8
    vaddsd %xmm8,%xmm7,%xmm7
    vmulsd %xmm7,%xmm7,%xmm7
    vmulsd k_quarter(%rip),%xmm7,%xmm7
    vaddsd %xmm7,%xmm6,%xmm12
    # b2
    vaddsd %xmm2,%xmm2,%xmm5
    vsubsd %xmm5,%xmm1,%xmm6
    vaddsd %xmm3,%xmm6,%xmm6
    vmulsd %xmm6,%xmm6,%xmm6
    vmulsd %xmm15,%xmm6,%xmm6
    vsubsd %xmm3,%xmm1,%xmm7
    vmulsd %xmm7,%xmm7,%xmm7
    vmulsd k_quarter(%rip),%xmm7,%xmm7
    vaddsd %xmm7,%xmm6,%xmm13
    # b3
    vaddsd %xmm3,%xmm3,%xmm5
    vsubsd %xmm5,%xmm2,%xmm6
    vaddsd %xmm4,%xmm6,%xmm6
    vmulsd %xmm6,%xmm6,%xmm6
    vmulsd %xmm15,%xmm6,%xmm6
    vmulsd k_three(%rip),%xmm2,%xmm7
    vmulsd k_four(%rip),%xmm3,%xmm8
    vsubsd %xmm8,%xmm7,%xmm7
    vaddsd %xmm4,%xmm7,%xmm7
    vmulsd %xmm7,%xmm7,%xmm7
    vmulsd k_quarter(%rip),%xmm7,%xmm7
    vaddsd %xmm7,%xmm6,%xmm14
    # tau
    vsubsd %xmm14,%xmm12,%xmm5
    vandpd k_abs(%rip),%xmm5,%xmm5
    vaddsd k_1e36(%rip),%xmm12,%xmm6
    vdivsd %xmm6,%xmm5,%xmm6
    vaddsd k_one(%rip),%xmm6,%xmm6
    vaddsd k_1e36(%rip),%xmm13,%xmm7
    vdivsd %xmm7,%xmm5,%xmm7
    vaddsd k_one(%rip),%xmm7,%xmm7
    vaddsd k_1e36(%rip),%xmm14,%xmm8
    vdivsd %xmm8,%xmm5,%xmm8
    vaddsd k_one(%rip),%xmm8,%xmm8
    # right
    WEIGHTS k_01, k_06, k_03
    vaddsd %xmm0,%xmm0,%xmm9
    vmulsd k_seven(%rip),%xmm1,%xmm10
    vsubsd %xmm10,%xmm9,%xmm9
    vmulsd k_eleven(%rip),%xmm2,%xmm10
    vaddsd %xmm10,%xmm9,%xmm9
    vmulsd %xmm12,%xmm9,%xmm9
    vdivsd k_six(%rip),%xmm9,%xmm9
    vmulsd k_five(%rip),%xmm2,%xmm10
    vsubsd %xmm1,%xmm10,%xmm10
    vaddsd %xmm3,%xmm3,%xmm11
    vaddsd %xmm11,%xmm10,%xmm10
    vmulsd %xmm13,%xmm10,%xmm10
    vdivsd k_six(%rip),%xmm10,%xmm10
    vaddsd %xmm2,%xmm2,%xmm11
    vmulsd k_five(%rip),%xmm3,%xmm5
    vaddsd %xmm5,%xmm11,%xmm11
    vsubsd %xmm4,%xmm11,%xmm11
    vmulsd %xmm14,%xmm11,%xmm11
    vdivsd k_six(%rip),%xmm11,%xmm11
    vaddsd %xmm10,%xmm9,%xmm9
    vaddsd %xmm11,%xmm9,%xmm9
    vmulsd 224(%rsp),%xmm9,%xmm9
    vmulsd 232(%rsp),%xmm2,%xmm5
    vaddsd %xmm5,%xmm9,%xmm9
    # left
    WEIGHTS k_03, k_06, k_01
    vmulsd k_five(%rip),%xmm1,%xmm10
    vsubsd %xmm0,%xmm10,%xmm10
    vaddsd %xmm2,%xmm2,%xmm11
    vaddsd %xmm11,%xmm10,%xmm10
    vmulsd %xmm12,%xmm10,%xmm10
    vdivsd k_six(%rip),%xmm10,%xmm10
    vaddsd %xmm1,%xmm1,%xmm11
    vmulsd k_five(%rip),%xmm2,%xmm5
    vaddsd %xmm5,%xmm11,%xmm11
    vsubsd %xmm3,%xmm11,%xmm11
    vmulsd %xmm13,%xmm11,%xmm11
    vdivsd k_six(%rip),%xmm11,%xmm11
    vaddsd %xmm11,%xmm10,%xmm10
    vmulsd k_eleven(%rip),%xmm2,%xmm11
    vmulsd k_seven(%rip),%xmm3,%xmm5
    vsubsd %xmm5,%xmm11,%xmm11
    vaddsd %xmm4,%xmm4,%xmm5
    vaddsd %xmm5,%xmm11,%xmm11
    vmulsd %xmm14,%xmm11,%xmm11
    vdivsd k_six(%rip),%xmm11,%xmm11
    vaddsd %xmm11,%xmm10,%xmm10
    vmulsd 224(%rsp),%xmm10,%xmm10
    vmulsd 232(%rsp),%xmm2,%xmm5
    vaddsd %xmm5,%xmm10,%xmm10
    # limiter
    vsubsd %xmm2,%xmm9,%xmm5
    vsubsd %xmm10,%xmm2,%xmm11
    vmulsd %xmm11,%xmm5,%xmm5
    vxorpd %xmm11,%xmm11,%xmm11
    vcmplesd %xmm11,%xmm5,%xmm5
    vblendvpd %xmm5,%xmm2,%xmm9,%xmm9
    vblendvpd %xmm5,%xmm2,%xmm10,%xmm10
    vmovsd %xmm10,(%r10,%rcx)
    vmovsd %xmm9,56(%r10,%rcx)
    add $8,%rcx
    cmp $56,%rcx
    jb 2b
    vmovsd 248(%rsp),%xmm0
    vmovsd 256(%rsp),%xmm1
    vmovsd 0(%r10),%xmm2
    vmaxsd %xmm0,%xmm2,%xmm2
    vmovsd %xmm2,0(%r10)
    vmovsd 32(%r10),%xmm2
    vmaxsd %xmm1,%xmm2,%xmm2
    vmovsd %xmm2,32(%r10)
    vmovsd 56(%r10),%xmm2
    vmaxsd %xmm0,%xmm2,%xmm2
    vmovsd %xmm2,56(%r10)
    vmovsd 88(%r10),%xmm2
    vmaxsd %xmm1,%xmm2,%xmm2
    vmovsd %xmm2,88(%r10)
.endm

.macro TINY off
    vmovsd \off(%rsp),%xmm5
    vcmpltsd 240(%rsp),%xmm5,%xmm6
    vcmpltsd %xmm5,%xmm4,%xmm7
    vandpd %xmm7,%xmm6,%xmm6
    vorpd %xmm6,%xmm3,%xmm3
.endm

.macro STATE q, u, f
    vmovsd \q(%rsp),%xmm0
    vmovsd \q+8(%rsp),%xmm1
    vmovsd \q+16(%rsp),%xmm2
    vmovsd \q+24(%rsp),%xmm3
    vmovsd \q+32(%rsp),%xmm4
    vmovsd \q+48(%rsp),%xmm5
    vmulsd %xmm1,%xmm1,%xmm6
    vmulsd %xmm2,%xmm2,%xmm7
    vaddsd %xmm7,%xmm6,%xmm6
    vmulsd %xmm3,%xmm3,%xmm7
    vaddsd %xmm7,%xmm6,%xmm6
    vmulsd k_half(%rip),%xmm0,%xmm7
    vmulsd %xmm6,%xmm7,%xmm7
    vaddsd %xmm5,%xmm7,%xmm7
    vmulsd %xmm1,%xmm0,%xmm8
    vmovsd %xmm0,\u(%rsp)
    vmovsd %xmm8,\u+8(%rsp)
    vmulsd %xmm2,%xmm0,%xmm6
    vmovsd %xmm6,\u+16(%rsp)
    vmulsd %xmm3,%xmm0,%xmm6
    vmovsd %xmm6,\u+24(%rsp)
    vmovsd %xmm7,\u+32(%rsp)
    vmovsd %xmm8,\f(%rsp)
    vmulsd %xmm1,%xmm8,%xmm6
    vaddsd %xmm4,%xmm6,%xmm6
    vmovsd %xmm6,\f+8(%rsp)
    vmulsd %xmm2,%xmm8,%xmm6
    vmovsd %xmm6,\f+16(%rsp)
    vmulsd %xmm3,%xmm8,%xmm6
    vmovsd %xmm6,\f+24(%rsp)
    vaddsd %xmm4,%xmm7,%xmm6
    vmulsd %xmm1,%xmm6,%xmm6
    vmovsd %xmm6,\f+32(%rsp)
.endm

.macro HLLK k
    vmulsd 352+8*\k(%rsp),%xmm15,%xmm0
    vmulsd 392+8*\k(%rsp),%xmm14,%xmm1
    vsubsd %xmm1,%xmm0,%xmm0
    vmovsd 312+8*\k(%rsp),%xmm2
    vsubsd 272+8*\k(%rsp),%xmm2,%xmm2
    vmulsd %xmm2,%xmm12,%xmm2
    vaddsd %xmm2,%xmm0,%xmm0
    vdivsd %xmm11,%xmm0,%xmm0
    vmovsd %xmm0,432+8*\k(%rsp)
.endm

.macro OUTK k, reg
    vsubsd 8*\k(%rcx),\reg,%xmm14
    vmulsd %xmm13,%xmm14,%xmm14
    vaddsd 8*\k(%rsi),%xmm14,%xmm14
    vmovsd %xmm14,432+8*\k(%rsp)
.endm

.macro CVEC p, d0, d1, d2, d3, d4
    vmovsd (\p),\d0
    vmovsd 8(\p),%xmm10
    vmovsd 16(\p),%xmm11
    vmovsd 24(\p),%xmm12
    vmulsd %xmm10,\d0,\d1
    vmulsd %xmm11,\d0,\d2
    vmulsd %xmm12,\d0,\d3
    vmulsd %xmm10,%xmm10,%xmm10
    vmulsd %xmm11,%xmm11,%xmm11
    vaddsd %xmm11,%xmm10,%xmm10
    vmulsd %xmm12,%xmm12,%xmm12
    vaddsd %xmm12,%xmm10,%xmm10
    vmulsd k_half(%rip),\d0,\d4
    vmulsd %xmm10,\d4,\d4
    vaddsd 48(\p),\d4,\d4
.endm

.macro FOUT k, a, b
    vsubsd \b,\a,%xmm10
    vmulsd %xmm13,%xmm10,%xmm10
    vaddsd 8*\k(%rax),%xmm10,%xmm10
    vmovsd %xmm10,8*\k(%rdi)
.endm

spark_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $480,%rsp
    mov %rsi,%rbx
    mov %rdx,%r12
    mov %r8,%r13
    mov %rdi,%r14
    mov %rcx,%rbp
    vmovsd %xmm0,240(%rsp)
    vmovsd %xmm1,248(%rsp)
    vmovsd %xmm2,256(%rsp)
    vmovsd %xmm3,264(%rsp)
    xor %r15d,%r15d
.Lface:
    imul $56,%r15,%rax
    lea 168(%rbx,%rax),%rax
    mov %rsp,%r10
    RECON
    imul $56,%r15,%rax
    lea 224(%rbx,%rax),%rax
    lea 112(%rsp),%r10
    RECON

    # tiny check
    vxorpd %xmm3,%xmm3,%xmm3
    vxorpd %xmm4,%xmm4,%xmm4
    TINY 56
    TINY 112
    TINY 88
    TINY 144
    vmovq %xmm3,%rdx
    test %rdx,%rdx
    jnz .Lzero

    STATE 56, 272, 352
    STATE 112, 312, 392
    vmovsd 96(%rsp),%xmm0
    vmulsd 88(%rsp),%xmm0,%xmm0
    vdivsd 56(%rsp),%xmm0,%xmm0
    vsqrtsd %xmm0,%xmm0,%xmm0
    vmovsd 152(%rsp),%xmm1
    vmulsd 144(%rsp),%xmm1,%xmm1
    vdivsd 112(%rsp),%xmm1,%xmm1
    vsqrtsd %xmm1,%xmm1,%xmm1
    vmovsd 64(%rsp),%xmm2
    vmovsd 120(%rsp),%xmm3
    vsubsd %xmm0,%xmm2,%xmm4
    vsubsd %xmm1,%xmm3,%xmm5
    vminsd %xmm5,%xmm4,%xmm14
    vaddsd %xmm0,%xmm2,%xmm4
    vaddsd %xmm1,%xmm3,%xmm5
    vmaxsd %xmm5,%xmm4,%xmm15
    vxorpd %xmm13,%xmm13,%xmm13

    test %rbp,%rbp
    jz .Lhllc
    mov (%r12,%r15,8),%rdx
    or 8(%r12,%r15,8),%rdx
    jz .Lhllc
    # HLL
    vcomisd %xmm13,%xmm14
    ja .LuseFL
    vcomisd %xmm13,%xmm15
    jb .LuseFR
    vmulsd %xmm14,%xmm15,%xmm12
    vsubsd %xmm14,%xmm15,%xmm11
    HLLK 0
    HLLK 1
    HLLK 2
    HLLK 3
    HLLK 4
    lea 432(%rsp),%rax
    jmp .Lvisc

.Lhllc:
    vcomisd %xmm13,%xmm14
    jae .LuseFL
    vmovsd 120(%rsp),%xmm1
    vsubsd %xmm1,%xmm15,%xmm0
    vsubsd 64(%rsp),%xmm14,%xmm2
    vmulsd 112(%rsp),%xmm0,%xmm3
    vmulsd 56(%rsp),%xmm2,%xmm4
    vsubsd %xmm4,%xmm3,%xmm5
    vmovsd 112(%rsp),%xmm6
    vmulsd %xmm1,%xmm6,%xmm6
    vmulsd %xmm0,%xmm6,%xmm6
    vmovsd 56(%rsp),%xmm7
    vmulsd 64(%rsp),%xmm7,%xmm7
    vmulsd %xmm2,%xmm7,%xmm7
    vsubsd %xmm7,%xmm6,%xmm6
    vaddsd 88(%rsp),%xmm6,%xmm6
    vsubsd 144(%rsp),%xmm6,%xmm6
    vdivsd %xmm5,%xmm6,%xmm10
    vmovsd 64(%rsp),%xmm7
    vsubsd %xmm7,%xmm10,%xmm7
    vmulsd %xmm7,%xmm4,%xmm11
    vaddsd 88(%rsp),%xmm11,%xmm11
    lea 56(%rsp),%rdx
    lea 272(%rsp),%rcx
    lea 352(%rsp),%rsi
    vmovapd %xmm14,%xmm13
    vxorpd %xmm8,%xmm8,%xmm8
    vcomisd %xmm8,%xmm10
    jae .LhaveK
    vcomisd %xmm8,%xmm15
    jb .LuseFR
    lea 112(%rsp),%rdx
    lea 312(%rsp),%rcx
    lea 392(%rsp),%rsi
    vmovapd %xmm15,%xmm13
.LhaveK:
    vmovsd (%rdx),%xmm0
    vmovsd 8(%rdx),%xmm1
    vmovsd 16(%rdx),%xmm2
    vmovsd 24(%rdx),%xmm3
    vmovsd 32(%rdx),%xmm4
    vsubsd %xmm1,%xmm13,%xmm5
    vsubsd %xmm10,%xmm13,%xmm6
    vmulsd %xmm5,%xmm0,%xmm7
    vdivsd %xmm6,%xmm7,%xmm7
    vmulsd %xmm10,%xmm7,%xmm8
    vmulsd %xmm2,%xmm0,%xmm9
    vmulsd %xmm5,%xmm9,%xmm9
    vdivsd %xmm6,%xmm9,%xmm9
    vmulsd %xmm3,%xmm0,%xmm3
    vmulsd %xmm5,%xmm3,%xmm3
    vdivsd %xmm6,%xmm3,%xmm3
    vmovsd 32(%rcx),%xmm12
    vmulsd %xmm5,%xmm12,%xmm12
    vdivsd %xmm6,%xmm12,%xmm12
    vmulsd %xmm10,%xmm11,%xmm14
    vmulsd %xmm1,%xmm4,%xmm15
    vsubsd %xmm15,%xmm14,%xmm14
    vdivsd %xmm6,%xmm14,%xmm14
    vaddsd %xmm14,%xmm12,%xmm12
    OUTK 0, %xmm7
    OUTK 1, %xmm8
    OUTK 2, %xmm9
    OUTK 3, %xmm3
    OUTK 4, %xmm12
    lea 432(%rsp),%rax
    jmp .Lvisc

.LuseFL:
    lea 352(%rsp),%rax
    jmp .Lvisc
.LuseFR:
    lea 392(%rsp),%rax
    jmp .Lvisc
.Lzero:
    vxorpd %xmm0,%xmm0,%xmm0
    vmovsd %xmm0,432(%rsp)
    vmovsd %xmm0,440(%rsp)
    vmovsd %xmm0,448(%rsp)
    vmovsd %xmm0,456(%rsp)
    vmovsd %xmm0,464(%rsp)
    lea 432(%rsp),%rax

.Lvisc:
    imul $56,%r15,%rdx
    lea 168(%rbx,%rdx),%rsi
    lea 224(%rbx,%rdx),%rdi
    vmovsd 8(%rsi),%xmm13
    vsubsd 8(%rdi),%xmm13,%xmm13
    vxorpd %xmm14,%xmm14,%xmm14
    vmaxsd %xmm14,%xmm13,%xmm13
    vmulsd 264(%rsp),%xmm13,%xmm13
    CVEC %rsi, %xmm0, %xmm1, %xmm2, %xmm3, %xmm4
    CVEC %rdi, %xmm5, %xmm6, %xmm7, %xmm8, %xmm9
    lea (%r15,%r15,4),%rdx
    lea (%r13,%rdx,8),%rdi
    FOUT 0, %xmm0, %xmm5
    FOUT 1, %xmm1, %xmm6
    FOUT 2, %xmm2, %xmm7
    FOUT 3, %xmm3, %xmm8
    FOUT 4, %xmm4, %xmm9

    inc %r15
    cmp %r14,%r15
    jle .Lface

    vzeroupper
    add $480,%rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size spark_faceflux, .-spark_faceflux

    .section .rodata
    .p2align 4
k_abs:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
k_one:   .double 1.0
k_zero:  .double 0.0
k_half:  .double 0.5
k_quarter: .double 0.25
k_three: .double 3.0
k_four:  .double 4.0
k_five:  .double 5.0
k_six:   .double 6.0
k_seven: .double 7.0
k_eleven: .double 11.0
k_12:    .double 12.0
k_13:    .double 13.0
k_01:    .double 0.1
k_03:    .double 0.3
k_06:    .double 0.6
k_075:   .double 0.75
k_085:   .double 0.85
k_1e99:  .double 1e-99
k_1e36:  .double 1e-36
    .section .note.GNU-stack,"",@progbits
