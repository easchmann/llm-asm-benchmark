    .text
    .globl ni_faceflux
    .type ni_faceflux,@function

# RECON ptr, side(1=right face value, 0=left face value), dst stack offset
.macro RECON ptr, side, dst
    # ---- flattening coefficient -> xmm15
    movsd   88(\ptr),%xmm0
    subsd   -24(\ptr),%xmm0
    andpd   ABSM(%rip),%xmm0            # d
    movsd   144(\ptr),%xmm1
    subsd   -80(\ptr),%xmm1
    andpd   ABSM(%rip),%xmm1
    maxsd   K1e99(%rip),%xmm1
    movapd  %xmm0,%xmm2
    divsd   %xmm1,%xmm2                 # b
    movsd   40(\ptr),%xmm3
    mulsd   32(\ptr),%xmm3
    movapd  %xmm0,%xmm4
    divsd   %xmm3,%xmm4                 # z
    movsd   C085(%rip),%xmm5
    subsd   %xmm2,%xmm5
    divsd   C010(%rip),%xmm5
    maxsd   ZERO(%rip),%xmm5
    minsd   ONE(%rip),%xmm5
    movsd   C075(%rip),%xmm6
    subsd   %xmm4,%xmm6
    divsd   C05(%rip),%xmm6
    minsd   ONE(%rip),%xmm6
    maxsd   %xmm6,%xmm5
    minsd   ONE(%rip),%xmm5
    movsd   64(\ptr),%xmm7
    cmpltsd 8(\ptr),%xmm7
    movapd  %xmm7,%xmm8
    andpd   %xmm5,%xmm7
    movsd   ONE(%rip),%xmm9
    andnpd  %xmm9,%xmm8
    orpd    %xmm8,%xmm7
    movapd  %xmm7,%xmm15
    xorl    %eax,%eax
1\@:
    movsd   -112(\ptr,%rax),%xmm0
    movsd   -56(\ptr,%rax),%xmm1
    movsd   (\ptr,%rax),%xmm2
    movsd   56(\ptr,%rax),%xmm3
    movsd   112(\ptr,%rax),%xmm4
    # b1
    movapd  %xmm1,%xmm8
    addsd   %xmm8,%xmm8
    movapd  %xmm0,%xmm5
    subsd   %xmm8,%xmm5
    addsd   %xmm2,%xmm5
    mulsd   %xmm5,%xmm5
    mulsd   K1312(%rip),%xmm5
    addsd   %xmm8,%xmm8
    movapd  %xmm0,%xmm9
    subsd   %xmm8,%xmm9
    movapd  %xmm2,%xmm10
    mulsd   K3(%rip),%xmm10
    addsd   %xmm10,%xmm9
    mulsd   %xmm9,%xmm9
    mulsd   K025(%rip),%xmm9
    addsd   %xmm9,%xmm5
    # b2
    movapd  %xmm2,%xmm8
    addsd   %xmm8,%xmm8
    movapd  %xmm1,%xmm6
    subsd   %xmm8,%xmm6
    addsd   %xmm3,%xmm6
    mulsd   %xmm6,%xmm6
    mulsd   K1312(%rip),%xmm6
    movapd  %xmm1,%xmm9
    subsd   %xmm3,%xmm9
    mulsd   %xmm9,%xmm9
    mulsd   K025(%rip),%xmm9
    addsd   %xmm9,%xmm6
    # b3
    movapd  %xmm3,%xmm8
    addsd   %xmm8,%xmm8
    movapd  %xmm2,%xmm7
    subsd   %xmm8,%xmm7
    addsd   %xmm4,%xmm7
    mulsd   %xmm7,%xmm7
    mulsd   K1312(%rip),%xmm7
    addsd   %xmm8,%xmm8
    movapd  %xmm2,%xmm9
    mulsd   K3(%rip),%xmm9
    subsd   %xmm8,%xmm9
    addsd   %xmm4,%xmm9
    mulsd   %xmm9,%xmm9
    mulsd   K025(%rip),%xmm9
    addsd   %xmm9,%xmm7
    # tau
    movapd  %xmm5,%xmm8
    subsd   %xmm7,%xmm8
    andpd   ABSM(%rip),%xmm8
    addsd   K1e36(%rip),%xmm5
    movapd  %xmm8,%xmm9
    divsd   %xmm5,%xmm9
    addsd   ONE(%rip),%xmm9
    movapd  %xmm9,%xmm5
    addsd   K1e36(%rip),%xmm6
    movapd  %xmm8,%xmm9
    divsd   %xmm6,%xmm9
    addsd   ONE(%rip),%xmm9
    movapd  %xmm9,%xmm6
    addsd   K1e36(%rip),%xmm7
    movapd  %xmm8,%xmm9
    divsd   %xmm7,%xmm9
    addsd   ONE(%rip),%xmm9
    movapd  %xmm9,%xmm7
    # ---- right-face value -> xmm8
    movapd  %xmm0,%xmm12
    addsd   %xmm12,%xmm12
    movapd  %xmm1,%xmm13
    mulsd   K7(%rip),%xmm13
    subsd   %xmm13,%xmm12
    movapd  %xmm2,%xmm13
    mulsd   K11(%rip),%xmm13
    addsd   %xmm13,%xmm12
    divsd   K6(%rip),%xmm12
    movapd  %xmm2,%xmm13
    mulsd   K5(%rip),%xmm13
    subsd   %xmm1,%xmm13
    movapd  %xmm3,%xmm14
    addsd   %xmm14,%xmm14
    addsd   %xmm14,%xmm13
    divsd   K6(%rip),%xmm13
    movapd  %xmm2,%xmm14
    addsd   %xmm14,%xmm14
    movapd  %xmm3,%xmm9
    mulsd   K5(%rip),%xmm9
    addsd   %xmm9,%xmm14
    subsd   %xmm4,%xmm14
    divsd   K6(%rip),%xmm14
    movapd  %xmm5,%xmm8
    mulsd   K01(%rip),%xmm8
    movapd  %xmm6,%xmm9
    mulsd   K06(%rip),%xmm9
    movapd  %xmm7,%xmm10
    mulsd   K03(%rip),%xmm10
    movapd  %xmm8,%xmm11
    addsd   %xmm9,%xmm11
    addsd   %xmm10,%xmm11
    mulsd   %xmm12,%xmm8
    mulsd   %xmm13,%xmm9
    mulsd   %xmm14,%xmm10
    addsd   %xmm9,%xmm8
    addsd   %xmm10,%xmm8
    divsd   %xmm11,%xmm8
    mulsd   %xmm15,%xmm8
    movsd   ONE(%rip),%xmm9
    subsd   %xmm15,%xmm9
    mulsd   %xmm2,%xmm9
    addsd   %xmm9,%xmm8
    # ---- left-face value -> xmm10
    movapd  %xmm1,%xmm12
    mulsd   K5(%rip),%xmm12
    subsd   %xmm0,%xmm12
    movapd  %xmm2,%xmm13
    addsd   %xmm13,%xmm13
    addsd   %xmm13,%xmm12
    divsd   K6(%rip),%xmm12
    movapd  %xmm1,%xmm13
    addsd   %xmm13,%xmm13
    movapd  %xmm2,%xmm14
    mulsd   K5(%rip),%xmm14
    addsd   %xmm14,%xmm13
    subsd   %xmm3,%xmm13
    divsd   K6(%rip),%xmm13
    movapd  %xmm2,%xmm14
    mulsd   K11(%rip),%xmm14
    movapd  %xmm3,%xmm9
    mulsd   K7(%rip),%xmm9
    subsd   %xmm9,%xmm14
    movapd  %xmm4,%xmm9
    addsd   %xmm9,%xmm9
    addsd   %xmm9,%xmm14
    divsd   K6(%rip),%xmm14
    movapd  %xmm5,%xmm10
    mulsd   K03(%rip),%xmm10
    movapd  %xmm6,%xmm11
    mulsd   K06(%rip),%xmm11
    movapd  %xmm7,%xmm9
    mulsd   K01(%rip),%xmm9
    movapd  %xmm10,%xmm5
    addsd   %xmm11,%xmm5
    addsd   %xmm9,%xmm5
    mulsd   %xmm12,%xmm10
    mulsd   %xmm13,%xmm11
    mulsd   %xmm14,%xmm9
    addsd   %xmm11,%xmm10
    addsd   %xmm9,%xmm10
    divsd   %xmm5,%xmm10
    mulsd   %xmm15,%xmm10
    movsd   ONE(%rip),%xmm9
    subsd   %xmm15,%xmm9
    mulsd   %xmm2,%xmm9
    addsd   %xmm9,%xmm10
    # ---- monotonicity check
    movapd  %xmm8,%xmm9
    subsd   %xmm2,%xmm9
    movapd  %xmm2,%xmm11
    subsd   %xmm10,%xmm11
    mulsd   %xmm11,%xmm9
    movsd   ZERO(%rip),%xmm11
    cmpltsd %xmm9,%xmm11
.if !\side
    movapd  %xmm10,%xmm8
.endif
    movapd  %xmm11,%xmm12
    andnpd  %xmm2,%xmm12
    andpd   %xmm11,%xmm8
    orpd    %xmm12,%xmm8
    movsd   %xmm8,\dst(%rsp,%rax)
    addq    $8,%rax
    cmpq    $56,%rax
    jb      1\@b
    # floors
    movsd   \dst(%rsp),%xmm0
    maxsd   8(%rsp),%xmm0
    movsd   %xmm0,\dst(%rsp)
    movsd   \dst+32(%rsp),%xmm0
    maxsd   16(%rsp),%xmm0
    movsd   %xmm0,\dst+32(%rsp)
.endm

# SIDE base, Uoff, Foff, csoff
.macro SIDE b, uo, fo, cso
    movsd   \b(%rsp),%xmm0
    movsd   \b+8(%rsp),%xmm1
    movsd   \b+16(%rsp),%xmm2
    movsd   \b+24(%rsp),%xmm3
    movsd   \b+32(%rsp),%xmm4
    movsd   \b+40(%rsp),%xmm5
    movsd   \b+48(%rsp),%xmm6
    movapd  %xmm5,%xmm7
    mulsd   %xmm4,%xmm7
    divsd   %xmm0,%xmm7
    sqrtsd  %xmm7,%xmm7
    movsd   %xmm7,\cso(%rsp)
    movsd   %xmm0,\uo(%rsp)
    movapd  %xmm0,%xmm8
    mulsd   %xmm1,%xmm8
    movsd   %xmm8,\uo+8(%rsp)
    movapd  %xmm0,%xmm9
    mulsd   %xmm2,%xmm9
    movsd   %xmm9,\uo+16(%rsp)
    movapd  %xmm0,%xmm10
    mulsd   %xmm3,%xmm10
    movsd   %xmm10,\uo+24(%rsp)
    movapd  %xmm1,%xmm11
    mulsd   %xmm1,%xmm11
    movapd  %xmm2,%xmm12
    mulsd   %xmm2,%xmm12
    addsd   %xmm12,%xmm11
    movapd  %xmm3,%xmm12
    mulsd   %xmm3,%xmm12
    addsd   %xmm12,%xmm11
    movapd  %xmm0,%xmm12
    mulsd   K05(%rip),%xmm12
    mulsd   %xmm11,%xmm12
    addsd   %xmm6,%xmm12
    movsd   %xmm12,\uo+32(%rsp)
    movapd  %xmm0,%xmm13
    mulsd   %xmm1,%xmm13
    movsd   %xmm13,\fo(%rsp)
    movapd  %xmm8,%xmm13
    mulsd   %xmm1,%xmm13
    addsd   %xmm4,%xmm13
    movsd   %xmm13,\fo+8(%rsp)
    mulsd   %xmm1,%xmm9
    movsd   %xmm9,\fo+16(%rsp)
    mulsd   %xmm1,%xmm10
    movsd   %xmm10,\fo+24(%rsp)
    movapd  %xmm12,%xmm13
    addsd   %xmm4,%xmm13
    mulsd   %xmm1,%xmm13
    movsd   %xmm13,\fo+32(%rsp)
.endm

.macro COPY src, dst
.irp off,0,8,16,24,32
    movsd   \src+\off(%rsp),%xmm0
    movsd   %xmm0,\dst+\off(%rsp)
.endr
.endm

# CONSQ ptr, dst
.macro CONSQ ptr, dst
    movsd   (\ptr),%xmm0
    movsd   8(\ptr),%xmm1
    movsd   16(\ptr),%xmm2
    movsd   24(\ptr),%xmm3
    movsd   %xmm0,\dst(%rsp)
    movapd  %xmm0,%xmm4
    mulsd   %xmm1,%xmm4
    movsd   %xmm4,\dst+8(%rsp)
    movapd  %xmm0,%xmm4
    mulsd   %xmm2,%xmm4
    movsd   %xmm4,\dst+16(%rsp)
    movapd  %xmm0,%xmm4
    mulsd   %xmm3,%xmm4
    movsd   %xmm4,\dst+24(%rsp)
    mulsd   %xmm1,%xmm1
    mulsd   %xmm2,%xmm2
    mulsd   %xmm3,%xmm3
    addsd   %xmm2,%xmm1
    addsd   %xmm3,%xmm1
    mulsd   %xmm0,%xmm1
    mulsd   K05(%rip),%xmm1
    addsd   48(\ptr),%xmm1
    movsd   %xmm1,\dst+32(%rsp)
.endm

ni_faceflux:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $552,%rsp
    movq    %rdi,%r12
    movq    %rsi,%r13
    movq    %rdx,%r14
    movq    %rcx,%r15
    movsd   %xmm0,0(%rsp)
    movsd   %xmm1,8(%rsp)
    movsd   %xmm2,16(%rsp)
    movsd   %xmm3,24(%rsp)
    leaq    112(%r13),%r9
    movq    %r14,%r10
    xorl    %ebx,%ebx
.Lface:
    RECON   %r9,1,64
    leaq    56(%r9),%rdx
    RECON   %rdx,0,128
    movsd   64(%rsp),%xmm0
    minsd   128(%rsp),%xmm0
    minsd   96(%rsp),%xmm0
    minsd   160(%rsp),%xmm0
    movsd   0(%rsp),%xmm1
    ucomisd %xmm0,%xmm1
    ja      .Lzero
    SIDE    64,256,352,448
    SIDE    128,304,400,456
    movsd   72(%rsp),%xmm0
    subsd   448(%rsp),%xmm0
    movsd   136(%rsp),%xmm1
    subsd   456(%rsp),%xmm1
    minsd   %xmm1,%xmm0
    movsd   %xmm0,464(%rsp)
    movsd   72(%rsp),%xmm0
    addsd   448(%rsp),%xmm0
    movsd   136(%rsp),%xmm1
    addsd   456(%rsp),%xmm1
    maxsd   %xmm1,%xmm0
    movsd   %xmm0,472(%rsp)
    testq   %r15,%r15
    jz      .Lhllc
    cmpq    $0,(%r10)
    jne     .Lhll
    cmpq    $0,8(%r10)
    jne     .Lhll
.Lhllc:
    movsd   464(%rsp),%xmm0
    xorpd   %xmm1,%xmm1
    ucomisd %xmm1,%xmm0
    jae     .LuseL
    movsd   472(%rsp),%xmm0
    ucomisd %xmm0,%xmm1
    ja      .LuseR
    movsd   64(%rsp),%xmm0
    movsd   464(%rsp),%xmm1
    subsd   72(%rsp),%xmm1
    mulsd   %xmm1,%xmm0             # mL
    movsd   128(%rsp),%xmm2
    movsd   472(%rsp),%xmm1
    subsd   136(%rsp),%xmm1
    mulsd   %xmm1,%xmm2             # mR
    movapd  %xmm2,%xmm3
    mulsd   136(%rsp),%xmm3
    movapd  %xmm0,%xmm4
    mulsd   72(%rsp),%xmm4
    subsd   %xmm4,%xmm3
    addsd   96(%rsp),%xmm3
    subsd   160(%rsp),%xmm3
    movapd  %xmm2,%xmm5
    subsd   %xmm0,%xmm5
    divsd   %xmm5,%xmm3             # qs
    movapd  %xmm3,%xmm14
    movapd  %xmm3,%xmm4
    subsd   72(%rsp),%xmm4
    mulsd   %xmm0,%xmm4
    addsd   96(%rsp),%xmm4
    movapd  %xmm4,%xmm15            # ps
    xorpd   %xmm1,%xmm1
    ucomisd %xmm1,%xmm14
    jae     .LchL
    leaq    128(%rsp),%rsi
    leaq    304(%rsp),%rdi
    leaq    400(%rsp),%rdx
    movsd   472(%rsp),%xmm13
    jmp     .Lstar
.LchL:
    leaq    64(%rsp),%rsi
    leaq    256(%rsp),%rdi
    leaq    352(%rsp),%rdx
    movsd   464(%rsp),%xmm13
.Lstar:
    movsd   (%rsi),%xmm0
    movsd   8(%rsi),%xmm1
    movsd   16(%rsi),%xmm2
    movsd   24(%rsi),%xmm3
    movsd   32(%rsi),%xmm4
    movsd   32(%rdi),%xmm5
    movapd  %xmm13,%xmm6
    subsd   %xmm1,%xmm6             # k
    movapd  %xmm13,%xmm7
    subsd   %xmm14,%xmm7            # d
    movapd  %xmm6,%xmm8
    divsd   %xmm7,%xmm8             # k/d
    movapd  %xmm0,%xmm9
    mulsd   %xmm8,%xmm9             # star0
    movapd  %xmm9,%xmm10
    subsd   (%rdi),%xmm10
    mulsd   %xmm13,%xmm10
    addsd   (%rdx),%xmm10
    movsd   %xmm10,200(%rsp)
    movapd  %xmm9,%xmm10
    mulsd   %xmm14,%xmm10
    subsd   8(%rdi),%xmm10
    mulsd   %xmm13,%xmm10
    addsd   8(%rdx),%xmm10
    movsd   %xmm10,208(%rsp)
    movapd  %xmm0,%xmm10
    mulsd   %xmm2,%xmm10
    mulsd   %xmm8,%xmm10
    subsd   16(%rdi),%xmm10
    mulsd   %xmm13,%xmm10
    addsd   16(%rdx),%xmm10
    movsd   %xmm10,216(%rsp)
    movapd  %xmm0,%xmm10
    mulsd   %xmm3,%xmm10
    mulsd   %xmm8,%xmm10
    subsd   24(%rdi),%xmm10
    mulsd   %xmm13,%xmm10
    addsd   24(%rdx),%xmm10
    movsd   %xmm10,224(%rsp)
    movapd  %xmm5,%xmm10
    mulsd   %xmm6,%xmm10
    movapd  %xmm15,%xmm11
    mulsd   %xmm14,%xmm11
    addsd   %xmm11,%xmm10
    movapd  %xmm4,%xmm11
    mulsd   %xmm1,%xmm11
    subsd   %xmm11,%xmm10
    divsd   %xmm7,%xmm10
    subsd   32(%rdi),%xmm10
    mulsd   %xmm13,%xmm10
    addsd   32(%rdx),%xmm10
    movsd   %xmm10,232(%rsp)
    jmp     .Lvisc
.Lhll:
    movsd   464(%rsp),%xmm0
    xorpd   %xmm1,%xmm1
    ucomisd %xmm1,%xmm0
    ja      .LuseL
    movsd   472(%rsp),%xmm0
    ucomisd %xmm0,%xmm1
    ja      .LuseR
    xorl    %eax,%eax
2:
    movsd   472(%rsp),%xmm0
    movsd   464(%rsp),%xmm1
    movapd  %xmm0,%xmm2
    mulsd   352(%rsp,%rax),%xmm2
    movapd  %xmm1,%xmm3
    mulsd   400(%rsp,%rax),%xmm3
    subsd   %xmm3,%xmm2
    movapd  %xmm0,%xmm4
    mulsd   %xmm1,%xmm4
    movsd   304(%rsp,%rax),%xmm5
    subsd   256(%rsp,%rax),%xmm5
    mulsd   %xmm5,%xmm4
    addsd   %xmm4,%xmm2
    movapd  %xmm0,%xmm6
    subsd   %xmm1,%xmm6
    divsd   %xmm6,%xmm2
    movsd   %xmm2,200(%rsp,%rax)
    addq    $8,%rax
    cmpq    $40,%rax
    jb      2b
    jmp     .Lvisc
.LuseL:
    COPY    352,200
    jmp     .Lvisc
.LuseR:
    COPY    400,200
    jmp     .Lvisc
.Lzero:
    xorpd   %xmm0,%xmm0
    movsd   %xmm0,200(%rsp)
    movsd   %xmm0,208(%rsp)
    movsd   %xmm0,216(%rsp)
    movsd   %xmm0,224(%rsp)
    movsd   %xmm0,232(%rsp)
.Lvisc:
    movsd   24(%rsp),%xmm0
    xorpd   %xmm1,%xmm1
    ucomisd %xmm1,%xmm0
    je      .Lstore
    leaq    56(%r9),%rdx
    CONSQ   %r9,256
    CONSQ   %rdx,304
    movsd   8(%r9),%xmm0
    subsd   64(%r9),%xmm0
    xorpd   %xmm1,%xmm1
    maxsd   %xmm1,%xmm0
    mulsd   24(%rsp),%xmm0
.irp off,0,8,16,24,32
    movsd   256+\off(%rsp),%xmm1
    subsd   304+\off(%rsp),%xmm1
    mulsd   %xmm0,%xmm1
    addsd   200+\off(%rsp),%xmm1
    movsd   %xmm1,200+\off(%rsp)
.endr
.Lstore:
.irp off,0,8,16,24,32
    movsd   200+\off(%rsp),%xmm0
    movsd   %xmm0,\off(%r8)
.endr
    addq    $40,%r8
    addq    $56,%r9
    addq    $8,%r10
    incq    %rbx
    cmpq    %r12,%rbx
    jbe     .Lface
    addq    $552,%rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size ni_faceflux,.-ni_faceflux

    .section .rodata
    .balign 16
ABSM:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
K1e99:  .double 1e-99
K1e36:  .double 1e-36
C085:   .double 0.85
C075:   .double 0.75
C010:   .double 0.10
C05:    .double 0.5
K05:    .double 0.5
ONE:    .double 1.0
ZERO:   .double 0.0
K1312:  .double 1.08333333333333333333
K025:   .double 0.25
K3:     .double 3.0
K5:     .double 5.0
K6:     .double 6.0
K7:     .double 7.0
K11:    .double 11.0
K01:    .double 0.1
K03:    .double 0.3
K06:    .double 0.6
    .section .note.GNU-stack,"",@progbits
