# spark_shockdetect - the spark shock-detection criterion
#
# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#
# SysV x86-64 argument assignment (integer registers are given to integer
# arguments in order of appearance):
#   integer arg 1: n     -> rdi
#   integer arg 2: q     -> rsi
#   sse      arg 1: tiny -> xmm0
#   integer arg 3: shock -> rdx      <-- NOT rcx!
#
# q layout: 7 doubles per cell, cells -1 .. n, stride 56 bytes,
# cell j base byte offset = 56*(j+1):
#   +0 rho, +8 u, +16 v, +24 w, +32 p, +40 gamma, +48 unused
# shock: n longs, output only.

        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
spark_shockdetect:
        mov     %rdi, %r9               # r9 = iteration counter (n)
        mov     %rsi, %r8               # r8 = q + 56*i  (&cell i-1 base)
        mov     %rdx, %rcx              # rcx = shock (output) pointer

.Lloop:
        # ---- c[i-1] = sqrt(gamma*p / max(rho, tiny)) ----
        movsd   40(%r8), %xmm2          # gamma[i-1]
        mulsd   32(%r8), %xmm2          # gamma * p
        movsd   0(%r8), %xmm3           # rho[i-1]
        maxsd   %xmm0, %xmm3            # max(rho, tiny)
        divsd   %xmm3, %xmm2
        sqrtsd  %xmm2, %xmm2            # xmm2 = c[i-1]

        # ---- c[i] ----
        movsd   96(%r8), %xmm4          # gamma[i]
        mulsd   88(%r8), %xmm4          # gamma * p
        movsd   56(%r8), %xmm3          # rho[i]
        maxsd   %xmm0, %xmm3            # max(rho, tiny)
        divsd   %xmm3, %xmm4
        sqrtsd  %xmm4, %xmm4            # xmm4 = c[i]

        # ---- c[i+1] ----
        movsd   152(%r8), %xmm5         # gamma[i+1]
        mulsd   144(%r8), %xmm5         # gamma * p
        movsd   112(%r8), %xmm3         # rho[i+1]
        maxsd   %xmm0, %xmm3            # max(rho, tiny)
        divsd   %xmm3, %xmm5
        sqrtsd  %xmm5, %xmm5            # xmm5 = c[i+1]

        # ---- cmin = min(c[i-1], c[i], c[i+1]) ----
        movapd  %xmm2, %xmm6
        minsd   %xmm4, %xmm6
        minsd   %xmm5, %xmm6            # xmm6 = cmin

        # ---- grad = |0.5 * (p[i+1] - p[i-1])| ----
        movsd   144(%r8), %xmm3         # p[i+1]
        subsd   32(%r8), %xmm3          # p[i+1] - p[i-1]
        mulsd   .Lhalf(%rip), %xmm3     # 0.5 * (p[i+1] - p[i-1])
        andpd   .Labs(%rip), %xmm3      # xmm3 = grad

        # ---- 0.5 * pmin ----
        movsd   32(%r8), %xmm2          # p[i-1]
        minsd   88(%r8), %xmm2          # min(p[i-1], p[i])
        minsd   144(%r8), %xmm2         # pmin
        mulsd   .Lhalf(%rip), %xmm2     # xmm2 = 0.5 * pmin

        # ---- div = 0.5 * (u[i+1] - u[i-1]) ----
        movsd   120(%r8), %xmm4         # u[i+1]
        subsd   8(%r8), %xmm4           # u[i+1] - u[i-1]
        mulsd   .Lhalf(%rip), %xmm4     # xmm4 = div

        # ---- neg = -(0.1 * cmin) ----
        movapd  %xmm6, %xmm5
        mulsd   .Lp1(%rip), %xmm5       # 0.1 * cmin
        xorpd   .Lsign(%rip), %xmm5     # xmm5 = -(0.1 * cmin)

        # ---- condition 1: grad >= 0.5 * pmin ----
        #      condition 2: -(0.1 * cmin) >= div
        comisd  %xmm2, %xmm3            # compare grad with 0.5*pmin
        jb      .Lzero                  # grad < 0.5*pmin (or unordered) -> 0
        comisd  %xmm4, %xmm5            # compare -(0.1*cmin) with div
        jb      .Lzero                  # neg < div (or unordered) -> 0

        movq    $1, (%rcx)              # shock[i] = 1
        jmp     .Lnext
.Lzero:
        movq    $0, (%rcx)              # shock[i] = 0
.Lnext:
        add     $8, %rcx                # next shock element
        add     $56, %r8                # advance one cell in q
        dec     %r9
        jnz     .Lloop

        ret
        .size   spark_shockdetect, . - spark_shockdetect

        .section .rodata
        .align  16
.Lhalf:         .double 0.5             # constant 0.5 (padded to 16B for andpd)
        .double 0.5
.Lp1:           .double 0.1             # constant 0.1
        .double 0.1
.Labs:          .quad 0x7fffffffffffffff # absolute-value mask (both lanes)
        .quad 0x7fffffffffffffff
.Lsign:         .quad 0x8000000000000000 # sign-flip mask (both lanes)
        .quad 0x8000000000000000
