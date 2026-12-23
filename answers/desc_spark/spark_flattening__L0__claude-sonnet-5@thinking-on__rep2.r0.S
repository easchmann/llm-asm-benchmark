/* x86-64 AT&T-syntax implementation of spark_flattening
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * Calling convention (SysV AMD64):
 *   rdi = n
 *   rsi = q
 *   rdx = flat
 */

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

    .align 8
.Lminval:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Linvden1:
    .double 10.0
.Linvden2:
    .double 2.0
.Lone:
    .double 1.0
.Lzero:
    .double 0.0

    .text

/*
 * COMPUTE_F : computes f(ii) as defined in the reference C code.
 * Input : r11 = ii (sign-extended 64-bit index), rsi = q pointer
 * Output: xmm0 = f value
 * Clobbers: rax, xmm1..xmm13
 */
    .macro COMPUTE_F
    mov   %r11, %rax
    add   $3, %rax
    imul  $56, %rax
    add   %rsi, %rax          /* rax = address of Q(ii,0) */

    /* dp = Q(ii+1,PRES) - Q(ii-1,PRES) */
    movsd 88(%rax), %xmm1
    movsd -24(%rax), %xmm2
    subsd %xmm2, %xmm1

    /* dp2 = Q(ii+2,PRES) - Q(ii-2,PRES) */
    movsd 144(%rax), %xmm3
    movsd -80(%rax), %xmm4
    subsd %xmm4, %xmm3

    /* ad = fabs(dp), ad2 = fabs(dp2) */
    movapd %xmm1, %xmm5
    andpd  .Labsmask(%rip), %xmm5
    movapd %xmm3, %xmm6
    andpd  .Labsmask(%rip), %xmm6

    /* beta = ad / max(ad2, 1e-99) */
    movsd  .Lminval(%rip), %xmm7
    movapd %xmm6, %xmm8
    maxsd  %xmm7, %xmm8
    movapd %xmm5, %xmm7
    divsd  %xmm8, %xmm7        /* xmm7 = beta */

    /* z = ad / (Q(ii,GAMC) * Q(ii,PRES)) */
    movsd  40(%rax), %xmm8     /* GAMC */
    movsd  32(%rax), %xmm9     /* PRES */
    mulsd  %xmm9, %xmm8
    movapd %xmm5, %xmm9
    divsd  %xmm8, %xmm9        /* xmm9 = z */

    /* f = clamp((0.85 - beta) / 0.10, 0.0, 1.0) */
    movsd  .Lc085(%rip), %xmm10
    subsd  %xmm7, %xmm10
    mulsd  .Linvden1(%rip), %xmm10
    minsd  .Lone(%rip), %xmm10
    maxsd  .Lzero(%rip), %xmm10

    /* if (Q(ii+1,VELX) < Q(ii-1,VELX)) ... else f = 1.0 */
    movsd  64(%rax), %xmm11    /* Q(ii+1,VELX) */
    movsd  -48(%rax), %xmm12   /* Q(ii-1,VELX) */
    comisd %xmm12, %xmm11
    jb     .Lfz\@
    movsd  .Lone(%rip), %xmm0
    jmp    .Lend\@
.Lfz\@:
    movsd  .Lc075(%rip), %xmm13
    subsd  %xmm9, %xmm13
    mulsd  .Linvden2(%rip), %xmm13
    minsd  .Lone(%rip), %xmm13
    movapd %xmm10, %xmm0
    maxsd  %xmm13, %xmm0
.Lend\@:
    .endm

    .globl spark_flattening
    .type spark_flattening,@function
spark_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    xor   %rcx, %rcx           /* i = 0 */

.Lloop:
    cmp   %rdi, %rcx
    jge   .Ldone_all

    movsd .Lone(%rip), %xmm15  /* m = 1.0 */

    /* ii = i - 1 */
    lea   -1(%rcx), %r11
    COMPUTE_F
    minsd %xmm0, %xmm15

    /* ii = i */
    mov   %rcx, %r11
    COMPUTE_F
    minsd %xmm0, %xmm15

    /* ii = i + 1 */
    lea   1(%rcx), %r11
    COMPUTE_F
    minsd %xmm0, %xmm15

    movsd %xmm15, (%rdx)
    add   $8, %rdx
    inc   %rcx
    jmp   .Lloop

.Ldone_all:
    ret

    .size spark_flattening, . - spark_flattening
