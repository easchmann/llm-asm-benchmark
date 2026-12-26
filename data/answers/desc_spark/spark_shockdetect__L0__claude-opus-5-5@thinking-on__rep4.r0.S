    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
# rdi = n, rsi = q, xmm0 = tiny, rdx = shock

# compute sound speed of cell at offset OFF from %r8 into \dst (uses \tmp)
.macro SOUND off, dst, tmp
    movsd   \off(%r8), \tmp          # r
    maxsd   %xmm0, \tmp              # r > tiny ? r : tiny
    movsd   \off+40(%r8), \dst       # gamma
    mulsd   \off+32(%r8), \dst       # gamma * p
    divsd   \tmp, \dst
    sqrtsd  \dst, \dst
.endm

spark_shockdetect:
    testq   %rdi, %rdi
    jle     .Ldone
    movq    %rsi, %r8                # pointer to cell i-1
    xorq    %rcx, %rcx               # i
    movsd   .Ldblmax(%rip), %xmm8
    movsd   .Lhalf(%rip), %xmm9
    movsd   .Ltenth(%rip), %xmm10
    movapd  .Labsmask(%rip), %xmm11
    movapd  .Lsignmask(%rip), %xmm12

.Lloop:
    # minp
    movapd  %xmm8, %xmm1
    minsd   32(%r8), %xmm1
    minsd   88(%r8), %xmm1
    minsd   144(%r8), %xmm1

    # minc
    movapd  %xmm8, %xmm2
    SOUND   0, %xmm3, %xmm4
    minsd   %xmm3, %xmm2
    SOUND   56, %xmm3, %xmm4
    minsd   %xmm3, %xmm2
    SOUND   112, %xmm3, %xmm4
    minsd   %xmm3, %xmm2

    # divv = 0.5*(u[i+1]-u[i-1])
    movsd   120(%r8), %xmm5
    subsd   8(%r8), %xmm5
    mulsd   %xmm9, %xmm5

    # gradp = |0.5*(p[i+1]-p[i-1])|
    movsd   144(%r8), %xmm6
    subsd   32(%r8), %xmm6
    mulsd   %xmm9, %xmm6
    andpd   %xmm11, %xmm6

    # 0.5*minp
    mulsd   %xmm9, %xmm1
    # -(0.1*minc)
    mulsd   %xmm10, %xmm2
    xorpd   %xmm12, %xmm2

    ucomisd %xmm1, %xmm6             # gradp >= 0.5*minp
    setae   %al
    ucomisd %xmm5, %xmm2             # -(0.1*minc) >= divv
    setae   %r9b
    andb    %r9b, %al
    movzbl  %al, %eax
    movq    %rax, (%rdx,%rcx,8)

    addq    $56, %r8
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.Lsignmask:
    .quad 0x8000000000000000, 0x8000000000000000
.Ldblmax:
    .quad 0x7fefffffffffffff
.Lhalf:
    .double 0.5
.Ltenth:
    .double 0.1

    .section .note.GNU-stack,"",@progbits
