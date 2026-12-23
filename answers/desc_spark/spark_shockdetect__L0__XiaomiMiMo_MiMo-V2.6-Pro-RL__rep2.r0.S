/*
 * spark_shockdetect.S
 *
 *   void spark_shockdetect(long n, const double *q, double tiny, long *shock);
 *
 * Cell layout: q points at cell -1, cell i (i = -1 .. n) starts at byte
 * offset 56*(i+1) from q, with the seven doubles
 *
 *     +0   DENS   density
 *     +8   VELX   x-velocity
 *     +16  VELY   y-velocity
 *     +24  VELZ   z-velocity
 *     +32  PRES   pressure
 *     +40  GAMC   adiabatic index (gamma)
 *     +48  RHOE   internal energy per unit volume
 *
 * Algorithm (exactly the semantics of the C reference code):
 *
 *   sound(i) = sqrt( gamc(i) * pres(i) / (dens(i) > tiny ? dens(i) : tiny) )
 *
 *   for each user cell i (0 <= i < n), over the 3-cell window i-1 .. i+1:
 *      minp = min pressures,  minc = min sound speeds
 *      divv  = 0.5 * (velx(i+1) - velx(i-1))
 *      gradp = |0.5 * (pres(i+1) - pres(i-1))|
 *      shock[i] = (gradp >= 0.5*minp) && (-(0.1*minc) >= divv)  ?  1 : 0
 *
 * All arithmetic is performed in double precision in the *same order* as
 * the C code, so results are bit-identical (no FMA contraction is used).
 * Only SSE2 instructions are used; the sqrt is done with sqrtsd, so no
 * library call is needed.  The sound speeds are kept in registers across
 * iterations (rolling 3-cell window) so each cell's sound speed is
 * evaluated only once (n+2 sqrt/div pairs in total).
 *
 * Register map (System V AMD64 ABI):
 *   entry   : rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *   loop    : rsi  = base address of cell i        (= q + 56*(i+1))
 *             rdx  = &shock[i]
 *             rdi  = number of cells left to process
 *             xmm4 = pres(i-1), xmm5 = pres(i)
 *             xmm6 = c(i-1),    xmm7 = c(i)
 *   invariants:
 *             xmm8 = tiny, xmm9 = 0.5, xmm10 = 0.1
 *             xmm11 = |x| mask, xmm12 = sign mask
 *   scratch : xmm0..xmm3, xmm13, xmm14, rax, rcx
 */

        .file   "spark_shockdetect.S"

        .text
        .p2align 4
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
spark_shockdetect:
        # ---- rdi = n, rsi = q, xmm0 = tiny, rdx = shock ----------------
        testq   %rdi, %rdi
        jle     .Ldone

        # ---- load the loop invariants --------------------------------
        movapd  %xmm0, %xmm8              # xmm8  = tiny
        movsd   .LC_half(%rip),  %xmm9    # xmm9  = 0.5
        movsd   .LC_tenth(%rip), %xmm10   # xmm10 = 0.1
        movsd   .LC_abs(%rip),   %xmm11   # xmm11 = 0x7fff...  (fabs)
        movsd   .LC_sgn(%rip),   %xmm12   # xmm12 = 0x8000...  (fneg)

        # ---- prime the window with cells -1 and 0 --------------------
        # cell -1 lives at 0(%rsi)
        movsd   (%rsi), %xmm0             # dens(-1)
        maxsd   %xmm8, %xmm0              # r = (r > tiny) ? r : tiny
        movsd   40(%rsi), %xmm1           # gamc(-1)
        movsd   32(%rsi), %xmm4           # pres(-1)  -> window p(i-1)
        mulsd   %xmm4, %xmm1              # gamc * pres
        divsd   %xmm0, %xmm1              # / r
        sqrtsd  %xmm1, %xmm6              # c(-1)     -> window c(i-1)

        # cell 0 lives at 56(%rsi)
        movsd   56(%rsi), %xmm0           # dens(0)
        maxsd   %xmm8, %xmm0
        movsd   96(%rsi), %xmm1           # gamc(0)
        movsd   88(%rsi), %xmm5           # pres(0)   -> window p(i)
        mulsd   %xmm5, %xmm1
        divsd   %xmm0, %xmm1
        sqrtsd  %xmm1, %xmm7              # c(0)      -> window c(i)

        addq    $56, %rsi                 # rsi = base of cell 0

        .p2align 4
.Lloop:
        # ---- sound speed and pressure of cell i+1 (base = 56(%rsi)) ---
        movsd   56(%rsi), %xmm0           # dens(i+1)
        maxsd   %xmm8, %xmm0              # (r > tiny) ? r : tiny
        movsd   88(%rsi), %xmm1           # pres(i+1)   -> p(i+1)
        movsd   96(%rsi), %xmm2           # gamc(i+1)
        mulsd   %xmm1, %xmm2              # gamc * pres
        divsd   %xmm0, %xmm2              # / r
        sqrtsd  %xmm2, %xmm3              # c(i+1)

        # ---- minp = min( p(i-1), p(i), p(i+1) ) ----------------------
        movapd  %xmm4, %xmm0
        minsd   %xmm5, %xmm0
        minsd   %xmm1, %xmm0              # xmm0 = minp

        # ---- minc = min( c(i-1), c(i), c(i+1) ) ----------------------
        movapd  %xmm6, %xmm2
        minsd   %xmm7, %xmm2
        minsd   %xmm3, %xmm2              # xmm2 = minc

        # ---- divv = 0.5 * ( velx(i+1) - velx(i-1) ) ------------------
        movsd   64(%rsi), %xmm13          # velx(i+1)
        subsd   -48(%rsi), %xmm13         # - velx(i-1)
        mulsd   %xmm9, %xmm13             # * 0.5

        # ---- gradp = | 0.5 * ( pres(i+1) - pres(i-1) ) | -------------
        movapd  %xmm1, %xmm14             # pres(i+1)
        subsd   %xmm4, %xmm14             # - pres(i-1)
        mulsd   %xmm9, %xmm14             # * 0.5
        andpd   %xmm11, %xmm14            # absolute value

        # ---- test 1: gradp >= 0.5 * minp -----------------------------
        mulsd   %xmm9, %xmm0              # xmm0 = 0.5 * minp
        comisd  %xmm0, %xmm14             # compare gradp ? 0.5*minp
        setae   %al                       # 1 iff gradp >= 0.5*minp (NaN -> 0)

        # ---- test 2: -(0.1 * minc) >= divv --------------------------
        mulsd   %xmm10, %xmm2             # 0.1 * minc
        xorpd   %xmm12, %xmm2             # negate
        comisd  %xmm13, %xmm2             # compare -(0.1*minc) ? divv
        setae   %cl                       # 1 iff above or equal (NaN -> 0)

        # ---- shock[i] = (test1 && test2) ? 1 : 0 ---------------------
        andb    %cl, %al
        movzbl  %al, %eax
        movq    %rax, (%rdx)

        # ---- slide the 3-cell window --------------------------------
        movapd  %xmm5, %xmm4              # p(i-1) <- p(i)
        movapd  %xmm1, %xmm5              # p(i)   <- p(i+1)
        movapd  %xmm7, %xmm6              # c(i-1) <- c(i)
        movapd  %xmm3, %xmm7              # c(i)   <- c(i+1)

        addq    $56, %rsi                 # next cell base
        addq    $8, %rdx                  # next shock[i]
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .align  16
.LC_half:
        .quad   0x3FE0000000000000        /* 0.5 (exact) */
.LC_tenth:
        .quad   0x3FB999999999999A        /* 0.1 (nearest double) */
.LC_abs:
        .quad   0x7FFFFFFFFFFFFFFF        /* sign-clearing mask */
.LC_sgn:
        .quad   0x8000000000000000        /* sign-flipping mask */

        .section .note.GNU-stack,"",@progbits
