# spark_shockdetect.S
#
# void spark_shockdetect(long n, const double *q, double tiny, long *shock);
#
# Bool calling convention (System V AMD64):
#   rdi = n , rsi = q , xmm0 = tiny , rdx = shock
#
# Cell i, value v lives at q[7*(i+1) + v], so one cell is 56 bytes:
#   +0  rho, +8 u, +16 v, +24 w, +32 p, +40 gamma, +48 e .
#
# In the main loop rsi points at the first byte of cell (i-1),
# i.e. rsi = q + 56*i.  With that base pointer the three cells involved
# in the output for cell i are
#
#              cell i-1          cell i          cell i+1
#   rho        rsi +  0         rsi + 56        rsi + 112
#   u          rsi +  8         rsi + 64        rsi + 120
#   p          rsi + 32         rsi + 88        rsi + 144
#   gamma      rsi + 40         rsi + 96        rsi + 152
#
# For each i in [0, n) we store 1 into shock[i] iff
#   cond1 : 0.5*|p[i+1] - p[i-1]| >= 0.5*min(p[i-1], p[i], p[i+1])
#   cond2 : 0.5*(u[i+1] - u[i-1]) <= -0.1*min_k c_k
#            c_k = sqrt(gamma_k * p_k / max(rho_k, tiny))
#
# Only caller-saved registers are used (no callee-saved state is touched),
# no other routine is called, and only SSE2 scalar instructions are needed.

        .text
        .p2align 4
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
spark_shockdetect:
        testq   %rdi, %rdi              # n <= 0: nothing to do
        jle     .Lreturn

        movsd   %xmm0, %xmm12           # xmm12 = tiny
        movsd   .Lhalf(%rip), %xmm13    # xmm13 = 0.5
        movsd   .Lnegtenth(%rip), %xmm14# xmm14 = -0.1
        movupd  .Labsmask(%rip), %xmm15 # xmm15 = |x| mask

        leaq    (%rdx,%rdi,8), %rdi     # rdi = one past end of shock[]

        .p2align 4
.Lloop:
        # ---------------- condition 1 -----------------------------------
        movsd   32(%rsi), %xmm0         # p[i-1]
        movsd   88(%rsi), %xmm1         # p[i  ]
        movsd   144(%rsi), %xmm2        # p[i+1]

        movapd  %xmm0, %xmm3            # pmin = min of the three pressures
        minsd   %xmm1, %xmm3
        minsd   %xmm2, %xmm3

        movapd  %xmm2, %xmm4
        subsd   %xmm0, %xmm4            # p[i+1] - p[i-1]
        andpd   %xmm15, %xmm4           # |dp|
        mulsd   %xmm13, %xmm4           # 0.5*|dp|
        mulsd   %xmm13, %xmm3           # 0.5*pmin

        comisd  %xmm3, %xmm4            # flags from (0.5|dp| - 0.5*pmin)
        setae   %al                     # al = cond1

        # ---------------- sound speeds of the three cells ----------------
        movsd   0(%rsi), %xmm5          # rho[i-1]
        maxsd   %xmm12, %xmm5           # max(rho, tiny)
        movsd   32(%rsi), %xmm6         # p[i-1]
        mulsd   40(%rsi), %xmm6         # gamma*p
        divsd   %xmm5, %xmm6            # c^2
        sqrtsd  %xmm6, %xmm6            # c0

        movsd   56(%rsi), %xmm7         # rho[i]
        maxsd   %xmm12, %xmm7
        movsd   88(%rsi), %xmm8         # p[i]
        mulsd   96(%rsi), %xmm8         # gamma*p
        divsd   %xmm7, %xmm8
        sqrtsd  %xmm8, %xmm8            # c1

        movsd   112(%rsi), %xmm9        # rho[i+1]
        maxsd   %xmm12, %xmm9
        movsd   144(%rsi), %xmm10       # p[i+1]
        mulsd   152(%rsi), %xmm10       # gamma*p
        divsd   %xmm9, %xmm10
        sqrtsd  %xmm10, %xmm10          # c2

        minsd   %xmm8, %xmm6            # min(c0, c1)
        minsd   %xmm10, %xmm6           # min over the three cells
        mulsd   %xmm14, %xmm6           # rhs = -0.1 * cmin

        # ---------------- condition 2 -----------------------------------
        movsd   120(%rsi), %xmm4        # u[i+1]
        subsd   8(%rsi), %xmm4          # u[i+1] - u[i-1]
        mulsd   %xmm13, %xmm4           # 0.5 * that

        comisd  %xmm6, %xmm4            # flags from (halfdu - rhs)
        setbe   %cl                     # cl = cond2

        # ---------------- store result ----------------------------------
        andb    %al, %cl                # cond1 && cond2
        movzbl  %cl, %eax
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
                .quad   0x7fffffffffffffff

        .section        .note.GNU-stack,"",@progbits
