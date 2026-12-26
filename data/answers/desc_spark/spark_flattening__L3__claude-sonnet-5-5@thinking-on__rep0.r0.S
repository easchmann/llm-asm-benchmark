    .text
    .globl spark_flattening
    .type spark_flattening, @function

# cell j relative to cell i is at byte offset 56*dj from %r8 (q + 56*(i+3))
# fields: +8 = x-velocity, +32 = pressure, +40 = gamma
.macro VAL off
    movsd   \off+56+32(%r8), %xmm1
    subsd   \off-56+32(%r8), %xmm1
    andpd   %xmm8, %xmm1                 # d
    movsd   \off+112+32(%r8), %xmm2
    subsd   \off-112+32(%r8), %xmm2
    andpd   %xmm8, %xmm2
    maxsd   %xmm15, %xmm2                # denominator, floored at 1e-99
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3                 # beta
    movapd  %xmm12, %xmm4
    subsd   %xmm3, %xmm4
    divsd   %xmm10, %xmm4
    minsd   %xmm9, %xmm4
    maxsd   %xmm14, %xmm4                # a
    movsd   \off+40(%r8), %xmm5
    mulsd   \off+32(%r8), %xmm5
    divsd   %xmm5, %xmm1                 # z
    movapd  %xmm13, %xmm6
    subsd   %xmm1, %xmm6
    divsd   %xmm11, %xmm6
    minsd   %xmm9, %xmm6                 # b
    maxsd   %xmm6, %xmm4                 # max(a,b)
    movsd   \off+56+8(%r8), %xmm7
    cmpltsd \off-56+8(%r8), %xmm7        # u(j+1) < u(j-1)
    andpd   %xmm7, %xmm4
    andnpd  %xmm9, %xmm7
    orpd    %xmm7, %xmm4                 # result in xmm4
.endm

spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone
    movsd   .Cabs(%rip), %xmm8
    movsd   .C1(%rip), %xmm9
    movsd   .C085(%rip), %xmm12
    movsd   .C075(%rip), %xmm13
    movapd  %xmm12, %xmm10
    subsd   %xmm13, %xmm10               # 0.85 - 0.75
    movsd   .C025(%rip), %xmm11
    movapd  %xmm13, %xmm0
    subsd   %xmm11, %xmm0
    movapd  %xmm0, %xmm11                # 0.75 - 0.25
    xorpd   %xmm14, %xmm14
    movsd   .C1e99(%rip), %xmm15
    leaq    168(%rsi), %r8
    xorl    %ecx, %ecx
.Lloop:
    VAL -56
    movapd  %xmm4, %xmm0
    VAL 0
    minsd   %xmm4, %xmm0
    VAL 56
    minsd   %xmm4, %xmm0
    movsd   %xmm0, (%rdx,%rcx,8)
    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop
.Ldone:
    ret
    .size spark_flattening, .-spark_flattening

    .section .rodata
    .align 8
.Cabs:  .quad 0x7fffffffffffffff
.C1:    .double 1.0
.C085:  .double 0.85
.C075:  .double 0.75
.C025:  .double 0.25
.C1e99: .double 1e-99
    .section .note.GNU-stack,"",@progbits
