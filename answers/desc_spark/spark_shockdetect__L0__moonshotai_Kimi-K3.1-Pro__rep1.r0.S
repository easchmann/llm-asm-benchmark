    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

# void spark_shockdetect(long n, const double *q, double tiny, long *shock)
#   n     = %rdi
#   q     = %rsi
#   tiny  = %xmm0
#   shock = %rdx

spark_shockdetect:
    movsd   %xmm0, %xmm15                 # Preserve tiny
    movsd   .LC_dbl_max(%rip), %xmm14

.Lcell_loop:
    # %rsi points to cell i-1.  Examine cells i-1, i, and i+1.
    movapd  %xmm14, %xmm1                 # minp = DBL_MAX
    movapd  %xmm14, %xmm2                 # minc = DBL_MAX
    movq    %rsi, %rax
    movl    $3, %ecx

.Lneighbor_loop:
    movsd   32(%rax), %xmm3               # p = Q(ii, PRES)

    # c = sqrt(gamma * p / (r > tiny ? r : tiny))
    movsd   40(%rax), %xmm4               # gamma
    mulsd   %xmm3, %xmm4
    movsd   (%rax), %xmm5                 # density
    maxsd   %xmm15, %xmm5
    divsd   %xmm5, %xmm4
    sqrtsd  %xmm4, %xmm4

    minsd   %xmm3, %xmm1                  # Update minp
    minsd   %xmm4, %xmm2                  # Update minc

    addq    $56, %rax                     # Seven doubles per cell
    decl    %ecx
    jne     .Lneighbor_loop

    # divv = 0.5 * (Q(i+1, VELX) - Q(i-1, VELX))
    movsd   120(%rsi), %xmm6
    subsd   8(%rsi), %xmm6
    mulsd   .LC_half(%rip), %xmm6

    # gradp = abs(0.5 * (Q(i+1, PRES) - Q(i-1, PRES)))
    movsd   144(%rsi), %xmm7
    subsd   32(%rsi), %xmm7
    mulsd   .LC_half(%rip), %xmm7
    andpd   .LC_abs_mask(%rip), %xmm7

    # Test gradp >= 0.5 * minp.
    mulsd   .LC_half(%rip), %xmm1
    comisd  %xmm1, %xmm7
    jb      .Lnot_shock

    # Test -(0.1 * minc) >= divv.
    mulsd   .LC_tenth(%rip), %xmm2
    xorpd   .LC_sign_mask(%rip), %xmm2
    comisd  %xmm6, %xmm2
    jb      .Lnot_shock

    movq    $1, (%rdx)
    jmp     .Lnext_cell

.Lnot_shock:
    movq    $0, (%rdx)

.Lnext_cell:
    addq    $56, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lcell_loop
    ret

    .size spark_shockdetect, .-spark_shockdetect

    .section .rodata
    .p2align 4
.LC_abs_mask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.LC_sign_mask:
    .quad   0x8000000000000000
    .quad   0x8000000000000000

    .p2align 3
.LC_dbl_max:
    .quad   0x7fefffffffffffff
.LC_half:
    .double 0.5
.LC_tenth:
    .double 0.1

    .section .note.GNU-stack,"",@progbits
