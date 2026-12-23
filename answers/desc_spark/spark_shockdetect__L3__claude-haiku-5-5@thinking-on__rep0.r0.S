# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#
# Cell j (-1 <= j <= n) starts at q + 56*(j+1) bytes.
# Field offsets within a cell: rho=0, u=8, v=16, w=24, p=32, gamma=40, e=48.
#
# Register use:
#   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
#   r8  = i (loop index)
#   r9  = cell i-1, r10 = cell i, r11 = cell i+1
#   xmm13 = |x| mask, xmm14 = 0.5, xmm15 = -0.1
#
# Sound speed of a cell: c = sqrt(gamma*p / max(rho, tiny)).

        .text

        # SOUND cell, dst, tmp   (dst = sqrt(gamma*p / max(rho,tiny)))
        .macro SOUND cell, dst, tmp
        movsd   0(\cell), \tmp          # rho
        maxsd   %xmm0, \tmp             # tmp = max(rho, tiny)
        movsd   40(\cell), \dst         # gamma
        mulsd   32(\cell), \dst         # gamma * p
        divsd   \tmp, \dst              # gamma * p / rho'
        sqrtsd  \dst, \dst              # c
        .endm

        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
spark_shockdetect:
        testq   %rdi, %rdi
        jle     .Ldone

        movsd   .LC_half(%rip), %xmm14  # 0.5
        movsd   .LC_m01(%rip), %xmm15   # -0.1
        movabsq $0x7fffffffffffffff, %rax
        movq    %rax, %xmm13            # absolute value mask

        movq    %rsi, %r9               # r9 = cell -1 (q + 0)
        xorl    %r8d, %r8d              # i = 0

.Lloop:
        cmpq    %rdi, %r8
        jge     .Ldone

        leaq    56(%r9), %r10           # cell i
        leaq    112(%r9), %r11          # cell i+1

        # --- pressures ---
        movsd   32(%r9), %xmm1          # p(i-1)
        movsd   32(%r10), %xmm2         # p(i)
        movsd   32(%r11), %xmm3         # p(i+1)

        movapd  %xmm1, %xmm4            # minp = min of the three
        minsd   %xmm2, %xmm4
        minsd   %xmm3, %xmm4

        movapd  %xmm3, %xmm5            # |p(i+1) - p(i-1)|
        subsd   %xmm1, %xmm5
        andpd   %xmm13, %xmm5

        mulsd   %xmm14, %xmm5           # a1 = 0.5 * |dp|
        mulsd   %xmm14, %xmm4           # b1 = 0.5 * minp

        # --- sound speeds ---
        SOUND   %r9,  %xmm6, %xmm7      # c(i-1)
        SOUND   %r10, %xmm8, %xmm7      # c(i)
        SOUND   %r11, %xmm9, %xmm7      # c(i+1)

        minsd   %xmm8, %xmm6            # minc = min of the three
        minsd   %xmm9, %xmm6
        mulsd   %xmm15, %xmm6           # rhs = -0.1 * minc

        # --- x-velocity difference ---
        movsd   8(%r11), %xmm10         # u(i+1)
        subsd   8(%r9), %xmm10          # u(i+1) - u(i-1)
        mulsd   %xmm14, %xmm10          # h = 0.5 * du

        xorl    %eax, %eax
        # cond1: a1 >= b1
        comisd  %xmm4, %xmm5
        jb      .Lstore
        # cond2: h <= rhs, i.e. rhs >= h
        comisd  %xmm10, %xmm6
        jb      .Lstore
        movl    $1, %eax

.Lstore:
        movq    %rax, (%rdx,%r8,8)      # shock[i] = 0 or 1

        addq    $56, %r9                # advance window by one cell
        incq    %r8
        jmp     .Lloop

.Ldone:
        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .align  8
.LC_half:
        .double 0.5
.LC_m01:
        .double -0.1

        .section .note.GNU-stack,"",@progbits
