# spark_shockdetect(long n, const double *q, double tiny, long *shock)
# System V AMD64: rdi = n, rsi = q, xmm0 = tiny, rdx = shock
#
# Cell i (-1 <= i <= n) record: q + 56*(i+1)
#   offset 0  = density, 8 = u, 32 = p, 40 = gamma
#
# Register use:
#   r8  = record of cell i (center)
#   r9  = shock output pointer
#   rcx = loop counter
#   xmm0 = tiny (preserved), xmm1..xmm7 scratch

        .text

# SOUNDSPEED ptr, dst, tmp
#   dst = sqrt(gamma * p / max(rho, tiny))
        .macro SOUNDSPEED ptr, dst, tmp
        movsd   40(\ptr), \dst         # gamma
        mulsd   32(\ptr), \dst         # gamma * p
        movsd   (\ptr), \tmp           # rho
        maxsd   %xmm0, \tmp            # max(rho, tiny)
        divsd   \tmp, \dst
        sqrtsd  \dst, \dst
        .endm

        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
spark_shockdetect:
        test    %rdi, %rdi
        jle     .Ldone

        mov     %rdi, %rcx             # remaining cells
        lea     56(%rsi), %r8          # record of cell 0
        mov     %rdx, %r9              # shock output

.Lloop:
        lea     -56(%r8), %r10         # record of cell i-1
        lea     56(%r8), %r11          # record of cell i+1

        # sound speeds of i-1, i, i+1
        SOUNDSPEED %r10, %xmm1, %xmm4
        SOUNDSPEED %r8,  %xmm2, %xmm4
        SOUNDSPEED %r11, %xmm3, %xmm4

        # c_min -> xmm1
        minsd   %xmm2, %xmm1
        minsd   %xmm3, %xmm1

        # p_min -> xmm5
        movsd   32(%r10), %xmm5
        minsd   32(%r8), %xmm5
        minsd   32(%r11), %xmm5

        # G = |0.5 * (p_{i+1} - p_{i-1})| -> xmm6
        movsd   32(%r11), %xmm6
        subsd   32(%r10), %xmm6
        mulsd   half(%rip), %xmm6
        movq    %xmm6, %rax
        btr     $63, %rax              # clear sign bit
        movq    %rax, %xmm6

        # 0.5 * p_min -> xmm5
        mulsd   half(%rip), %xmm5

        # D = 0.5 * (u_{i+1} - u_{i-1}) -> xmm7
        movsd   8(%r11), %xmm7
        subsd   8(%r10), %xmm7
        mulsd   half(%rip), %xmm7

        # t = -0.1 * c_min -> xmm1
        mulsd   tenth_neg(%rip), %xmm1

        # cond1: G >= 0.5*p_min  (ucomisd src, dst compares dst with src)
        ucomisd %xmm5, %xmm6
        setae   %al

        # cond2: D <= -0.1*c_min  <=> t >= D
        ucomisd %xmm7, %xmm1
        setae   %dl

        and     %dl, %al
        movzbq  %al, %rax
        mov     %rax, (%r9)

        add     $56, %r8
        add     $8, %r9
        dec     %rcx
        jnz     .Lloop

.Ldone:
        ret

        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .align  8
half:
        .quad   0x3FE0000000000000     # 0.5
tenth_neg:
        .quad   0xBFB999999999999A     # -0.1

        .section .note.GNU-stack,"",@progbits
