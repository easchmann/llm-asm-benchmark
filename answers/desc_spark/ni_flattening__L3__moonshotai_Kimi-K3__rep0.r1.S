    .text
    .globl  ni_flattening
    .type   ni_flattening, @function

# void ni_flattening(long n, const double *q, double *flat)
#   rdi = n, rsi = q, rdx = flat
#
# Cell c (numbered -2 .. n+1) occupies q[7*(c+2) .. 7*(c+3)-1].
# r8 walks the base address of cell i, i.e. q + 56*(i+2).
# Offsets relative to r8 (each cell = 56 bytes):
#   p[i-2] : -80      p[i-1]: -24      p[i]  :  32      p[i+1]:  88      p[i+2]: 144
#   vx[i]  :   8      vx[i+1]:  64      gamma:  40

ni_flattening:
    movsd   C_ABS(%rip),  %xmm8         # 0x7fff...f (double absolute-value mask)
    movsd   C_TINY(%rip), %xmm9         # 1e-99
    movsd   C_085(%rip),  %xmm10        # 0.85
    movsd   C_010(%rip),  %xmm11        # 0.10
    movsd   C_075(%rip),  %xmm12        # 0.75
    movsd   C_050(%rip),  %xmm13        # 0.50
    movsd   C_ONE(%rip),  %xmm14        # 1.0

    lea     112(%rsi), %r8              # &q[7*(0+2)]
    xorl    %ecx, %ecx                  # i = 0
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    # d = |p[i+1] - p[i-1]|
    movsd   88(%r8), %xmm0
    subsd   -24(%r8), %xmm0
    andpd   %xmm8, %xmm0                # xmm0 = d

    # denom = max(|p[i+2] - p[i-2]|, 1e-99)
    movsd   144(%r8), %xmm1
    subsd   -80(%r8), %xmm1
    andpd   %xmm8, %xmm1
    maxsd   %xmm9, %xmm1                # xmm1 = denom

    # Deceleration test: flatten only when vx[i+1] < vx[i]
    movsd   64(%r8), %xmm2              # vx[i+1]
    ucomisd 8(%r8), %xmm2               # compare vx[i+1] : vx[i]
    jb      .Lflatten
    movsd   %xmm14, %xmm3               # result = 1.0
    jmp     .Lstore

.Lflatten:
    # b = d / denom ; A = clamp((0.85 - b)/0.10, 0, 1)
    movsd   %xmm0, %xmm2
    divsd   %xmm1, %xmm2                # b
    movsd   %xmm10, %xmm3               # 0.85
    subsd   %xmm2, %xmm3                # 0.85 - b
    divsd   %xmm11, %xmm3               # (0.85 - b)/0.10
    xorpd   %xmm4, %xmm4
    maxsd   %xmm4, %xmm3                # >= 0
    minsd   %xmm14, %xmm3               # <= 1   -> A

    # z = d / (gamma[i]*p[i]) ; B = min((0.75 - z)/0.50, 1)
    movsd   40(%r8), %xmm5              # gamma[i]
    mulsd   32(%r8), %xmm5              # gamma[i]*p[i]
    movsd   %xmm0, %xmm6
    divsd   %xmm5, %xmm6                # z
    movsd   %xmm12, %xmm7               # 0.75
    subsd   %xmm6, %xmm7                # 0.75 - z
    divsd   %xmm13, %xmm7               # (0.75 - z)/0.50
    minsd   %xmm14, %xmm7               # B

    # flat[i] = min(max(A, B), 1)
    maxsd   %xmm7, %xmm3
    minsd   %xmm14, %xmm3

.Lstore:
    movsd   %xmm3, (%rdx,%rcx,8)        # flat[i]
    addq    $1, %rcx
    addq    $56, %r8                    # next cell
    cmpq    %rdi, %rcx
    jb      .Lloop

.Ldone:
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .align 8
C_ABS:  .quad   0x7fffffffffffffff
C_TINY: .double 1e-99
C_085:  .double 0.85
C_010:  .double 0.1
C_075:  .double 0.75
C_050:  .double 0.5
C_ONE:  .double 1.0

    .section .note.GNU-stack,"",@progbits
