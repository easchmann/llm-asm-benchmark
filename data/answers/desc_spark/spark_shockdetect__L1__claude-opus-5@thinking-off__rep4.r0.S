        .text
        .globl spark_shockdetect
        .type   spark_shockdetect, @function

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#   rdi = n
#   rsi = q   (points at cell -1)
#   xmm0 = tiny
#   rdx = shock
#
# cell stride = 7 doubles = 56 bytes
#   +0  rho
#   +8  u
#   +16 v
#   +24 w
#   +32 p
#   +40 gamma
#   +48 eint

spark_shockdetect:
        testq   %rdi, %rdi
        jle     .Ldone

        # rsi currently -> cell -1 base.
        # Registers used:
        #   xmm0 : tiny
        #   xmm1 : p[i-1]   xmm2 : p[i]   xmm3 : p[i+1]
        #   xmm4 : c[i-1]   xmm5 : c[i]   xmm6 : c[i+1]
        #   xmm7 : scratch
        #   xmm8 : 0.5
        #   xmm9 : 0.1
        #   xmm10: abs mask
        #   xmm11: scratch

        movsd   .Lhalf(%rip), %xmm8
        movsd   .Ltenth(%rip), %xmm9
        movsd   .Labsmask(%rip), %xmm10

        # ---- prologue: compute p,c for cells -1 and 0 ----
        # cell -1 at (rsi)
        movsd   32(%rsi), %xmm1             # p[-1]
        movsd   40(%rsi), %xmm7             # gamma[-1]
        mulsd   %xmm1, %xmm7                # gamma*p
        movsd   (%rsi), %xmm11              # rho[-1]
        maxsd   %xmm0, %xmm11               # max(rho,tiny)
        divsd   %xmm11, %xmm7
        sqrtsd  %xmm7, %xmm4                # c[-1]

        # cell 0 at 56(rsi)
        movsd   88(%rsi), %xmm2             # p[0]
        movsd   96(%rsi), %xmm7             # gamma[0]
        mulsd   %xmm2, %xmm7
        movsd   56(%rsi), %xmm11            # rho[0]
        maxsd   %xmm0, %xmm11
        divsd   %xmm11, %xmm7
        sqrtsd  %xmm7, %xmm5                # c[0]

        # rcx = pointer to cell i+1 base = cell 1 = q + 112
        leaq    112(%rsi), %rcx
        # r8 = pointer to cell i-1 base = cell -1 = q
        movq    %rsi, %r8
        xorq    %rax, %rax                  # i = 0

.Lloop:
        # ---- c[i+1], p[i+1] from (%rcx) ----
        movsd   32(%rcx), %xmm3             # p[i+1]
        movsd   40(%rcx), %xmm7             # gamma[i+1]
        mulsd   %xmm3, %xmm7
        movsd   (%rcx), %xmm11              # rho[i+1]
        maxsd   %xmm0, %xmm11
        divsd   %xmm11, %xmm7
        sqrtsd  %xmm7, %xmm6                # c[i+1]

        # ---- pmin = min(p[i-1], p[i], p[i+1]) ----
        movapd  %xmm1, %xmm7
        minsd   %xmm2, %xmm7
        minsd   %xmm3, %xmm7                # pmin

        # ---- cmin = min(c[i-1], c[i], c[i+1]) ----
        movapd  %xmm4, %xmm11
        minsd   %xmm5, %xmm11
        minsd   %xmm6, %xmm11               # cmin

        # ---- grad = |0.5*(p[i+1]-p[i-1])| ----
        movapd  %xmm3, %xmm12
        subsd   %xmm1, %xmm12
        mulsd   %xmm8, %xmm12
        andpd   %xmm10, %xmm12              # grad

        # ---- thresh = 0.5 * pmin ----
        mulsd   %xmm8, %xmm7                # 0.5*pmin

        # ---- div = 0.5*(u[i+1]-u[i-1]) ----
        movsd   8(%rcx), %xmm13             # u[i+1]
        subsd   8(%r8), %xmm13              # u[i+1]-u[i-1]
        mulsd   %xmm8, %xmm13               # div

        # ---- lhs2 = -(0.1*cmin) ----
        mulsd   %xmm9, %xmm11               # 0.1*cmin
        xorpd   %xmm14, %xmm14
        subsd   %xmm11, %xmm14              # -(0.1*cmin)

        # ---- combine: grad >= thresh  &&  lhs2 >= div ----
        xorl    %r9d, %r9d
        comisd  %xmm7, %xmm12               # grad vs thresh
        jb      .Lstore                     # also taken (CF=1) only if below; unordered sets CF=1 too
        comisd  %xmm13, %xmm14              # lhs2 vs div
        jb      .Lstore
        movl    $1, %r9d
.Lstore:
        movq    %r9, (%rdx,%rax,8)

        # ---- shift window ----
        movapd  %xmm2, %xmm1                # p[i-1] <- p[i]
        movapd  %xmm3, %xmm2                # p[i]   <- p[i+1]
        movapd  %xmm5, %xmm4                # c[i-1] <- c[i]
        movapd  %xmm6, %xmm5                # c[i]   <- c[i+1]

        addq    $56, %rcx
        addq    $56, %r8
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Lloop

.Ldone:
        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .align 8
.Lhalf:
        .quad   0x3fe0000000000000          # 0.5
.Ltenth:
        .quad   0x3fb999999999999a          # 0.1
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
