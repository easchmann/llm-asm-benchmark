        .text
        .globl  spark_flattening
        .type   spark_flattening, @function

#  void spark_flattening(long n, const double *q, double *flat)
#      rdi = n,  rsi = q,  rdx = flat
#
#  Cell k, field v  ->  q[7*(k+3)+v].
#  With P = q + 56*(k+3) pointing at cell k field 0:
#      u(k-1) = -48(P)   u(k+1) =  64(P)
#      p(k-2) = -80(P)   p(k-1) = -24(P)   p(k) = 32(P)
#      p(k+1) =  88(P)   p(k+2) = 144(P)   gamma(k) = 40(P)
#
#  Guard cells -3..-1 and n..n+2 make every access above legal for k = -1..n.

# ---------------------------------------------------------------------------
#  EVAL <dst> : dst <- val(k) for the cell k addressed by %rax.
#  Clobbers xmm0..xmm3.  Constants in xmm6,xmm7,xmm10..xmm15.
# ---------------------------------------------------------------------------
        .macro  EVAL dst
        vmovsd   88(%rax), %xmm0            # p(k+1)
        vsubsd  -24(%rax), %xmm0, %xmm0     # p(k+1) - p(k-1)
        vandpd   %xmm6, %xmm0, %xmm0        # d = |p(k+1) - p(k-1)|

        vmovsd  144(%rax), %xmm1            # p(k+2)
        vsubsd  -80(%rax), %xmm1, %xmm1     # p(k+2) - p(k-2)
        vandpd   %xmm6, %xmm1, %xmm1        # |p(k+2) - p(k-2)|
        vmaxsd   %xmm15, %xmm1, %xmm1       # but no less than 1e-99
        vdivsd   %xmm1, %xmm0, %xmm1        # beta = d / that

        vmovsd   40(%rax), %xmm2            # gamma(k)
        vmulsd   32(%rax), %xmm2, %xmm2     # gamma(k) * p(k)
        vdivsd   %xmm2, %xmm0, %xmm2        # z = d / (gamma*p)

        vsubsd   %xmm1, %xmm10, %xmm1       # 0.85 - beta
        vmulsd   %xmm11, %xmm1, %xmm1       # / (0.85 - 0.75)
        vmaxsd   %xmm7,  %xmm1, %xmm1       # clamp at 0
        vminsd   %xmm14, %xmm1, %xmm1       # clamp at 1

        vsubsd   %xmm2, %xmm12, %xmm2       # 0.75 - z
        vmulsd   %xmm13, %xmm2, %xmm2       # / (0.75 - 0.25)
        vminsd   %xmm14, %xmm2, %xmm2       # cap at 1

        vmaxsd   %xmm2, %xmm1, %xmm1        # larger of the two

        vmovsd   64(%rax), %xmm3            # u(k+1)
        vcmpltsd -48(%rax), %xmm3, %xmm3    # mask = u(k+1) < u(k-1)
        vblendvpd %xmm3, %xmm1, %xmm14, \dst   # mask ? val : 1.0
        .endm

        .align  16
spark_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        # ---------------- constants ----------------
        vmovsd  .LC085(%rip),  %xmm10       # 0.85
        vmovsd  .LCr10(%rip),  %xmm11       # 1/(0.85-0.75) = 10.0
        vmovsd  .LC075(%rip),  %xmm12       # 0.75
        vmovsd  .LCr2(%rip),   %xmm13       # 1/(0.75-0.25) =  2.0
        vmovsd  .LCone(%rip),  %xmm14       # 1.0
        vmovsd  .LCtiny(%rip), %xmm15       # 1e-99
        vxorpd  %xmm7, %xmm7, %xmm7         # 0.0
        vmovsd  .LCabs(%rip),  %xmm6        # 0x7fffffffffffffff

        addq    $168, %rsi                  # rsi -> cell 0, field 0

        # ------- prologue: val(-1) -> xmm8, val(0) -> xmm9 -------
        leaq    -56(%rsi), %rax             # cell -1
        EVAL    %xmm8
        movq    %rsi, %rax                  # cell 0
        EVAL    %xmm9

        leaq    56(%rsi), %rax              # cell 1 : first "i+1"
        movq    %rdi, %rcx                  # loop counter = n

        .align  16
.Lloop:
        EVAL    %xmm4                       # val(i+1)

        vminsd  %xmm9, %xmm8, %xmm5         # min(val(i-1), val(i))
        vminsd  %xmm4, %xmm5, %xmm5         # min with val(i+1)
        vmovsd  %xmm5, (%rdx)

        vmovapd %xmm9, %xmm8                # slide the window
        vmovapd %xmm4, %xmm9

        addq    $56, %rax                   # next cell
        addq    $8,  %rdx
        decq    %rcx
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_flattening, .-spark_flattening

        .section .rodata
        .align  8
.LC085: .quad   0x3feb333333333333          # 0.85
.LC075: .quad   0x3fe8000000000000          # 0.75
.LCr10: .double 10.0
.LCr2:  .double 2.0
.LCone: .double 1.0
.LCtiny:.double 1e-99
.LCabs: .quad   0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
