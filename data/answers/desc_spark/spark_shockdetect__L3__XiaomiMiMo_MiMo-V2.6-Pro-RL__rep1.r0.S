# spark_shockdetect.S
#
# void spark_shockdetect(long n, const double *q, double tiny, long *shock);
#
# Calling convention (System V AMD64):
#   rdi = n        , rsi = q        , xmm0 = tiny        , rdx = shock
#
# Cell i, value v lives at q[7*(i+1) + v], so one cell occupies 56 bytes
# and the layout of a cell is
#   +0  rho, +8 u, +16 w, +24 w, +32 p, +40 gamma, +48 e .
#
# Inside the main loop rsi points at the first byte of the block of cell
# (i-1), i.e. rsi = q + 56*i.  With that base pointer the three cells that
# matter for output cell i are:
#
#              cell i-1          cell i          cell i+1
#   rho        rsi +  0         rsi + 56        rsi + 112
#   u          rsi +  8         rsi + 64        rsi + 120
#   p          rsi + 32         rsi + 88        rsi + 144
#   gamma      rsi + 40         rsi + 96        rsi + 152
#
# For each cell i (0 <= i < n) we compute
#   cond1 : 0.5*|p[i+1] - p[i-1]|  >=  0.5*min(p[i-1],p[i],p[i+1])
#   cond2 : 0.5*(u[i+1] - u[i-1])  <= -0.1*min_k c_k ,
#             c_k = sqrt(gamma_k*p_k / max(rho_k, tiny))
# and store 1 or 0 into shock[i].
#
# Since sqrt() is monotonically non-decreasing and correctly rounded,
# min_k sqrt(x_k) == sqrt(min_k x_k), so only one square root is needed.
#
# Only SSE2 scalar instructions are used; no other routine is called.

        .text
        .p2align 4
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
spark_shockdetect:
        testq   %rdi, %rdi              # n <= 0: nothing to do (defensive)
        jle     .Lreturn

        movsd   %xmm0, %xmm12           # xmm12 = tiny
        movsd   .Lhalf(%rip), %xmm13    # xmm13 = 0.5
        movsd   .Lnegtenth(%rip), %xmm14# xmm14 = -0.1
        movupd  .Labsmask(%rip), %xmm15 # xmm15 = abs mask (0x7ff...)

        leaq    (%rdx,%rdi,8), %rdi     # rdi = end of shock[] (byte pointer)

        .p2align 4
.Lloop:
        # ---------- condition 1 -------------------------------------------
        movsd   32(%rsi), %xmm0         # p[i-1]
        movsd   88(%rsi), %xmm1         # p[i  ]
        movsd   144(%rsi), %xmm2        # p[i+1]

        movapd  %xmm0, %xmm3            # min of the three pressures
        minsd   %xmm1, %xmm3
        minsd   %xmm2, %xmm3            # xmm3 = pmin

        movapd  %xmm2, %xmm4
        subsd   %xmm0, %xmm4            # p[i+1] - p[i-1]
        andpd   %xmm15, %xmm4           # |dp|
        mulsd   %xmm13, %xmm4           # 0.5*|dp|
        mulsd   %xmm13, %xmm3           # 0.5*pmin

        comisd  %xmm3, %xmm4            # flags as (0.5|dp| - 0.5 pmin)
        setae   %al                     # al = cond1  (+0 / +1)

        # ---------- sound speeds c0, c1, c2 -------------------------------
        movsd   0(%rsi), %xmm2          # rho[i-1]
        maxsd   %xmm12, %xmm2           # max(rho, tiny)
        movsd   40(%rsi), %xmm3         # gamma[i-1]
        movsd   32(%rsi), %xmm4         # p[i-1]
        mulsd   %xmm4, %xmm3            # gamma*p
        divsd   %xmm2, %xmm3            # c0^2

        movsd   56(%rsi), %xmm5         # rho[i]
        maxsd   %xmm12, %xmm5
        movsd   96(%rsi), %xmm6         # gamma[i]
        movsd   88(%rsi), %xmm7         # p[i]
        mulsd   %xmm7, %xmm6
        divsd   %xmm5, %xmm6            # c1^2

        movsd   112(%rsi), %xmm8        # rho[i+1]
        maxsd   %xmm12, %xmm8
        movsd   152(%rsi), %xmm9        # gamma[i+1]
        movsd   144(%rsi), %xmm10       # p[i+1]
        mulsd   %xmm10, %xmm9
        divsd   %xmm8, %xmm9            # c2^2

        minsd   %xmm6, %xmm3            # min(c0^2, c1^2)
        minsd   %xmm9, %xmm3            # min over the three cells
        sqrtsd  %xmm3, %xmm3            # cmin
        mulsd   %xmm14, %xmm3           # rhs = -0.1 * cmin

        # ---------- condition 2 -------------------------------------------
        movsd   120(%rsi), %xmm4        # u[i+1]  (x-velocity)
        movsd   8(%rsi), %xmm5          # u[i-1]
        subsd   %xmm5, %xmm4            # u[i+1] - u[i-1]
        mulsd   %xmm13, %xmm4           # 0.5 * that

        comisd  %xmm3, %xmm4            # flags as (halfdu - rhs)
        setbe   %bl                     # bl = cond2

        # ---------- store result ------------------------------------------
        andb    %al, %bl                # cond1 && cond2
        movzbl  %bl, %eax
        movq    %rax, (%rdx)

        addq    $8, %rdx
        addq    $56, %rsi
        cmpq    %rdi, %rdx
        jne     .Lloop

.Lreturn:
        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section        .rodata
        .p2align 4
.Lhalf:         .double 0.5
.Lnegtenth:     .double -0.1
.Labsmask:      .quad   0x7fffffffffffffff
                .quad   0

        .section        .note.GNU-stack,"",@progbits
