.section .rodata
.align 16
ABSMASK:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
.align 8
ONE:
    .double 1.0
ZERO:
    .double 0.0
C085:
    .double 0.85
C01:
    .double 0.1
C075:
    .double 0.75
C05:
    .double 0.5
EPS:
    .double 1e-99

.section .text
.globl spark_flattening
.type spark_flattening, @function
spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    xor %ecx, %ecx            # i = 0
.Louter:
    cmp %rdi, %rcx
    jge .Lret

    movsd ONE(%rip), %xmm0    # m = 1.0

    # r8 = pointer to cell (i-1) : rsi + 56*((i-1)+3) = rsi + 56*(i+2)
    mov %rcx, %rax
    add $2, %rax
    imul $56, %rax
    add %rsi, %rax
    mov %rax, %r8

    mov $3, %r9d              # 3 inner iterations: ii = i-1, i, i+1
.Linner:
    # dp = PRES(ii+1) - PRES(ii-1)
    movsd 88(%r8), %xmm1      # PRES(ii+1)  (base+56+32)
    movsd -24(%r8), %xmm2     # PRES(ii-1)  (base-56+32)
    subsd %xmm2, %xmm1
    andpd ABSMASK(%rip), %xmm1   # ad = |dp|

    # dp2 = PRES(ii+2) - PRES(ii-2)
    movsd 144(%r8), %xmm3     # PRES(ii+2)  (base+112+32)
    movsd -80(%r8), %xmm4     # PRES(ii-2)  (base-112+32)
    subsd %xmm4, %xmm3
    andpd ABSMASK(%rip), %xmm3   # ad2 = |dp2|

    movsd EPS(%rip), %xmm6
    maxsd %xmm6, %xmm3        # ad2' = max(ad2, eps)

    movapd %xmm1, %xmm5
    divsd %xmm3, %xmm5        # beta = ad / ad2'

    movsd 40(%r8), %xmm6      # GAMC(ii)
    movsd 32(%r8), %xmm7      # PRES(ii)
    mulsd %xmm7, %xmm6        # gamc*pres

    movapd %xmm1, %xmm2
    divsd %xmm6, %xmm2        # z = ad / (gamc*pres)

    movsd C085(%rip), %xmm4
    subsd %xmm5, %xmm4        # 0.85 - beta
    movsd C01(%rip), %xmm6
    divsd %xmm6, %xmm4        # f = (0.85-beta)/0.1

    movsd ONE(%rip), %xmm6
    minsd %xmm6, %xmm4        # f = min(f, 1.0)
    movsd ZERO(%rip), %xmm6
    maxsd %xmm6, %xmm4        # f = max(f, 0.0)

    movsd 64(%r8), %xmm6      # VELX(ii+1)
    movsd -48(%r8), %xmm7     # VELX(ii-1)
    comisd %xmm7, %xmm6       # compare VELX(ii+1) vs VELX(ii-1)
    jb .Lfz_branch
    movsd ONE(%rip), %xmm4    # f = 1.0
    jmp .Lmerge
.Lfz_branch:
    movsd C075(%rip), %xmm6
    subsd %xmm2, %xmm6        # 0.75 - z
    movsd C05(%rip), %xmm7
    divsd %xmm7, %xmm6        # fz = (0.75-z)/0.5
    movsd ONE(%rip), %xmm7
    minsd %xmm7, %xmm6        # fz = min(fz, 1.0)
    maxsd %xmm6, %xmm4        # f = max(f, fz)
.Lmerge:
    minsd %xmm4, %xmm0        # m = min(m, f)

    add $56, %r8
    dec %r9d
    jnz .Linner

    movsd %xmm0, (%rdx,%rcx,8)
    inc %rcx
    jmp .Louter

.Lret:
    ret
.size spark_flattening, . - spark_flattening
