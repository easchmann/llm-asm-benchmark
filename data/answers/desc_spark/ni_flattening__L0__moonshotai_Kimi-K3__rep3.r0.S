/* void ni_flattening(long n, const double *q, double *flat)
 *
 *   rdi = n, rsi = q, rdx = flat   (System V AMD64 ABI)
 *
 * Scalar SSE2 implementation.  For cell i the base address of its
 * 7-double block is q + 56*(i+2); all needed values are loaded with
 * fixed offsets relative to a running base pointer.
 *
 * Offsets relative to base = q + 56*(i+2):
 *   Q(i-2,PRES) :  -80        Q(i,VELX) :   8
 *   Q(i-1,PRES) :  -24        Q(i,PRES) :  32
 *   Q(i+1,PRES) :   88        Q(i,GAMC) :  40
 *   Q(i+2,PRES) :  144        Q(i+1,VELX): 64
 */
    .text
    .p2align 4,,15
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    movq    %rdi, %rcx               # loop counter = n
    leaq    112(%rsi), %r8           # base of cell 0: q + 56*(0+2)
    movaps  .Labsmask(%rip), %xmm15  # fabs() mask
    xorpd   %xmm14, %xmm14           # constant 0.0
    testq   %rcx, %rcx
    jle     .Lret                    # n >= 1 per contract; guard anyway
.Lloop:
    /* dp = |Q(i+1,PRES) - Q(i-1,PRES)| */
    movsd    88(%r8), %xmm1
    subsd   -24(%r8), %xmm1
    andpd   %xmm15, %xmm1            # xmm1 = |dp|
    /* dp2 = |Q(i+2,PRES) - Q(i-2,PRES)| */
    movsd   144(%r8), %xmm2
    subsd   -80(%r8), %xmm2
    andpd   %xmm15, %xmm2            # xmm2 = |dp2|
    /* denom = dp2 > 1e-99 ? dp2 : 1e-99   (dp2 >= 0, so max works;
       NaN/equal cases yield src2, matching the C ternary) */
    maxsd   .Ltiny(%rip), %xmm2
    /* b = dp / denom */
    movaps  %xmm1, %xmm0
    divsd   %xmm2, %xmm0             # xmm0 = b
    /* z = dp / (gamma * pres) */
    movsd   40(%r8), %xmm3           # Q(i,GAMC)
    mulsd   32(%r8), %xmm3           # * Q(i,PRES)
    divsd   %xmm3, %xmm1             # xmm1 = z
    /* a = (0.85 - b) / 0.10 */
    movsd   .Lc85(%rip), %xmm4
    subsd   %xmm0, %xmm4
    divsd   .Lc10(%rip), %xmm4       # xmm4 = a
    /* clamp: a = min(a,1) then max(a,0); minsd/maxsd return src2
       on NaN/unordered, which reproduces the C ternaries exactly */
    minsd   .Lone(%rip), %xmm4
    maxsd   %xmm14, %xmm4            # xmm4 = a in [0,1]
    /* if (Q(i+1,VELX) < Q(i,VELX)) ... */
    movsd   8(%r8), %xmm6            # vx(i)
    ucomisd 64(%r8), %xmm6           # vx(i) ? vx(i+1)
    jbe     .Lf_one                  # fz wanted only if vx(i) > vx(i+1)
                                     # (CF=0,ZF=0; NaN -> false, as in C)
    /* fz = (0.75 - z) / 0.50, capped at 1 */
    movsd   .Lc75(%rip), %xmm7
    subsd   %xmm1, %xmm7
    divsd   .Lc50(%rip), %xmm7
    minsd   .Lone(%rip), %xmm7       # fz = min(fz,1)
    /* f = a > fz ? a : fz */
    maxsd   %xmm7, %xmm4             # xmm4 = f
    jmp     .Lstore
.Lf_one:
    movsd   .Lone(%rip), %xmm4       # f = 1.0
.Lstore:
    /* flat[i] = f < 1.0 ? f : 1.0 */
    minsd   .Lone(%rip), %xmm4
    movsd   %xmm4, (%rdx)
    addq    $56, %r8                 # next cell (7 doubles)
    addq    $8, %rdx                 # next output
    decq    %rcx
    jne     .Lloop
.Lret:
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata.cst16,"aM",@progbits,16
    .p2align 4
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff

    .section .rodata.cst8,"aM",@progbits,8
    .p2align 3
.Ltiny:
    .double 1e-99
.Lc85:
    .double 0.85
.Lc10:
    .double 0.1
.Lone:
    .double 1.0
.Lc75:
    .double 0.75
.Lc50:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
