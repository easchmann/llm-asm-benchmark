# spark_shockdetect(long n, const double *q, double tiny, long *shock)
# System V AMD64 ABI: rdi = n, rsi = q, xmm0 = tiny, rdx = shock
# Uses only caller-saved integer and SSE2 registers; no stack frame, no calls.
#
# Cell k's base address is q + 56*(k+1). Field offsets:
#   0 DENS, 8 VELX, 16 VELY, 24 VELZ, 32 PRES, 40 GAMC, 48 RHOE
#
# Sound speeds of cells i-1, i, i+1 are kept in a sliding window of registers
# (xmm1, xmm2, xmm3), so each cell's sound speed is computed exactly once.
# Min and max operations are arranged to match the C ternary semantics,
# including NaN behaviour.

        .section .rodata
        .p2align 4
.LHALF:   .double 0.5
.LPOINT1: .double 0.1
.LDBLMAX: .double 1.7976931348623157e308
          .p2align 4
.LABSMASK:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.LSIGNMASK: .quad 0x8000000000000000, 0x8000000000000000

        .text
        .globl spark_shockdetect
        .type  spark_shockdetect, @function

# SOUND reg, dst, tmp
#   dst = sqrt(GAMC*PRES / (DENS > tiny ? DENS : tiny))   for the cell at (reg)
# Uses xmm0 = tiny. Clobbers dst and tmp.
        .macro SOUND reg, dst, tmp
        movsd   (\reg), \dst          # dst = density
        maxsd   %xmm0, \dst           # dst = (dst > tiny) ? dst : tiny
        movsd   40(\reg), \tmp        # tmp = gamma
        mulsd   32(\reg), \tmp        # tmp = gamma * pressure
        divsd   \dst, \tmp            # tmp = gamma * pressure / denom
        sqrtsd  \tmp, \dst            # dst = sqrt(tmp)
        .endm

spark_shockdetect:
        test    %rdi, %rdi
        jle     .Ldone

        xorl    %eax, %eax            # i = 0
        movq    %rsi, %r8             # r8 = base of cell i-1 (cell -1)
        lea     56(%rsi), %r9         # r9 = base of cell 0

        SOUND   %r8, %xmm1, %xmm6     # xmm1 = sound(cell i-1)
        SOUND   %r9, %xmm2, %xmm6     # xmm2 = sound(cell i)

.Lloop:
        lea     112(%r8), %r9         # r9 = base of cell i+1
        SOUND   %r9, %xmm3, %xmm6     # xmm3 = sound(cell i+1)

        # minp (xmm4), minc (xmm5): acc = (acc < v) ? acc : v, starting at DBL_MAX
        movsd   .LDBLMAX(%rip), %xmm4
        movsd   .LDBLMAX(%rip), %xmm5

        movsd   32(%r8), %xmm7        # p(i-1)
        minsd   %xmm7, %xmm4
        minsd   %xmm1, %xmm5

        movsd   88(%r8), %xmm7        # p(i)
        minsd   %xmm7, %xmm4
        minsd   %xmm2, %xmm5

        movsd   144(%r8), %xmm7       # p(i+1)
        minsd   %xmm7, %xmm4
        minsd   %xmm3, %xmm5

        # divv (xmm6) = 0.5 * (vx(i+1) - vx(i-1))
        movsd   120(%r8), %xmm6       # vx(i+1)
        subsd   8(%r8), %xmm6         # - vx(i-1)
        mulsd   .LHALF(%rip), %xmm6

        # gradp (xmm7) = |0.5 * (p(i+1) - p(i-1))|
        movsd   144(%r8), %xmm7       # p(i+1)
        subsd   32(%r8), %xmm7        # - p(i-1)
        mulsd   .LHALF(%rip), %xmm7
        andpd   .LABSMASK(%rip), %xmm7

        # A (xmm4) = 0.5 * minp
        mulsd   .LHALF(%rip), %xmm4

        # cond1 (r10b) = gradp >= A  (unordered -> false)
        xorl    %r10d, %r10d
        comisd  %xmm4, %xmm7
        setae   %r10b

        # t (xmm5) = -(0.1 * minc); cond2 (r11b) = t >= divv
        mulsd   .LPOINT1(%rip), %xmm5
        xorpd   .LSIGNMASK(%rip), %xmm5
        xorl    %r11d, %r11d
        comisd  %xmm6, %xmm5
        setae   %r11b

        andb    %r11b, %r10b
        movzbl  %r10b, %r10d
        movq    %r10, (%rdx,%rax,8)   # shock[i] = cond1 && cond2

        # slide the window: S(i-1) <- S(i), S(i) <- S(i+1)
        movapd  %xmm2, %xmm1
        movapd  %xmm3, %xmm2

        addq    $56, %r8
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Lloop

.Ldone:
        ret

        .size spark_shockdetect, .-spark_shockdetect

        .section .note.GNU-stack,"",@progbits
