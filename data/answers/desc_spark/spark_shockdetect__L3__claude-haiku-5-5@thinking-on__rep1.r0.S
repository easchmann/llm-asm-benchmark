# spark_shockdetect(long n, const double *q, double tiny, long *shock)
# System V AMD64: rdi = n, rsi = q, xmm0 = tiny, rdx = shock
#
# Cell k (k = -1 .. n) starts at q + 56*(k+1) bytes.
# r8 points at cell i-1 for the current i, so cell i is at r8+56 and cell i+1 at r8+112.
# Field offsets within a cell: density +0, u +8, pressure +32, gamma +40.

        .section .rodata
        .p2align 4
.Labsmask:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
        .p2align 3
.Lhalf:
        .double 0.5
.Lneg01:
        .double -0.1

        .text

# SOUND off, dst
#   dst = sqrt( gamma*p / max(rho, tiny) ) for the cell at byte offset \off from r8.
#   Clobbers xmm2. Expects tiny in xmm0.
        .macro SOUND off, dst
        movsd   \off+40(%r8), \dst      # gamma
        mulsd   \off+32(%r8), \dst      # gamma*p
        movsd   \off(%r8), %xmm2        # rho
        maxsd   %xmm0, %xmm2            # rho_eff = max(rho, tiny)
        divsd   %xmm2, \dst             # gamma*p / rho_eff
        sqrtsd  \dst, \dst              # sound speed
        .endm

        .globl spark_shockdetect
        .type spark_shockdetect, @function
spark_shockdetect:
        testq   %rdi, %rdi
        jle     .Lret
        movq    %rsi, %r8               # r8 -> cell i-1 (i = 0)
        xorl    %eax, %eax              # i = 0

.Lloop:
        # ---- pressure condition: 0.5*|p(i+1)-p(i-1)| >= 0.5*min(p) ----
        movsd   144(%r8), %xmm1         # p(i+1)
        movsd   32(%r8), %xmm2          # p(i-1)
        movsd   88(%r8), %xmm3          # p(i)

        movapd  %xmm1, %xmm4
        subsd   %xmm2, %xmm4            # p(i+1) - p(i-1)
        andpd   .Labsmask(%rip), %xmm4  # absolute value
        mulsd   .Lhalf(%rip), %xmm4     # ha = 0.5*|dp|

        minsd   %xmm1, %xmm2            # min(p(i-1), p(i+1))
        minsd   %xmm3, %xmm2            # min of all three
        mulsd   .Lhalf(%rip), %xmm2     # hb = 0.5*minp

        comisd  %xmm2, %xmm4            # compare ha with hb
        jb      .Lnoshock               # ha < hb (or unordered): no shock

        # ---- velocity condition: 0.5*(u(i+1)-u(i-1)) <= -0.1*min(c) ----
        movsd   120(%r8), %xmm1         # u(i+1)
        subsd   8(%r8), %xmm1           # u(i+1) - u(i-1)
        mulsd   .Lhalf(%rip), %xmm1     # hdu

        SOUND   0, %xmm6                # c(i-1)
        SOUND   56, %xmm7               # c(i)
        minsd   %xmm7, %xmm6
        SOUND   112, %xmm7              # c(i+1)
        minsd   %xmm7, %xmm6            # minc
        mulsd   .Lneg01(%rip), %xmm6    # b = -0.1*minc

        comisd  %xmm1, %xmm6            # compare b with hdu
        jb      .Lnoshock               # b < hdu: no shock

        movq    $1, (%rdx)
        jmp     .Lnext

.Lnoshock:
        movq    $0, (%rdx)

.Lnext:
        addq    $8, %rdx
        addq    $56, %r8
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Lloop

.Lret:
        ret
        .size spark_shockdetect, .-spark_shockdetect

        .section .note.GNU-stack,"",@progbits
