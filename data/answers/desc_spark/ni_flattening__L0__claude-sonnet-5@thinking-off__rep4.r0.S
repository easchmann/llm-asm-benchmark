/* ni_flattening: void ni_flattening(long n, const double *q, double *flat)
 *
 * Memory layout:
 *   q holds n+4 cells numbered -2..n+1, 7 doubles per cell:
 *     DENS=0, VELX=1, VELY=2, VELZ=3, PRES=4, GAMC=5, RHOE=6
 *   Q(i, v) = q[7 * (i + 2) + v]
 *
 * flat[i] for 0 <= i < n computed per the reference C code.
 *
 * SysV AMD64:
 *   rdi = n, rsi = q, rdx = flat
 */

    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    /* Keep q in rsi (unchanged), flat pointer moved to r13 for stable use,
       loop counter in rax, n in rdi (unchanged, used for compare). */
    movq    %rdx, %r13              /* r13 = flat */
    xorq    %rax, %rax              /* i = 0 */

    movsd   .Lc_eps(%rip), %xmm10
    movsd   .Lc_b_hi(%rip), %xmm11
    movsd   .Lc_b_inv(%rip), %xmm12
    movsd   .Lc_z_hi(%rip), %xmm13
    movsd   .Lc_z_inv(%rip), %xmm14
    movsd   .Lc_one(%rip), %xmm15

.Lloop:
    leaq    2(%rax), %rcx           /* rcx = cell index for i (i+2) */

    leaq    -1(%rcx), %r8           /* idx(i-1) */
    leaq    1(%rcx), %r9            /* idx(i+1) */
    leaq    -2(%rcx), %r10          /* idx(i-2) */
    leaq    2(%rcx), %r11           /* idx(i+2) */

    /* each cell is 7 doubles = 56 bytes; byte offset = idx*56 */

    leaq    (,%r9,8), %rdx
    movsd   32(%rsi,%rdx,7), %xmm0  /* Q(i+1,PRES) */
    leaq    (,%r8,8), %rdx
    movsd   32(%rsi,%rdx,7), %xmm1  /* Q(i-1,PRES) */
    subsd   %xmm1, %xmm0            /* dp */

    leaq    (,%r11,8), %rdx
    movsd   32(%rsi,%rdx,7), %xmm2  /* Q(i+2,PRES) */
    leaq    (,%r10,8), %rdx
    movsd   32(%rsi,%rdx,7), %xmm3  /* Q(i-2,PRES) */
    subsd   %xmm3, %xmm2            /* dp2 */

    andpd   .Lc_absmask(%rip), %xmm0   /* |dp| */
    andpd   .Lc_absmask(%rip), %xmm2   /* |dp2| */

    maxsd   %xmm10, %xmm2            /* dp2 = max(dp2, 1e-99) */

    movapd  %xmm0, %xmm4
    divsd   %xmm2, %xmm4             /* b = dp/dp2 */

    leaq    (,%rcx,8), %rdx
    movsd   32(%rsi,%rdx,7), %xmm5   /* Q(i,PRES) */
    movsd   40(%rsi,%rdx,7), %xmm6   /* Q(i,GAMC) */

    movapd  %xmm5, %xmm7
    mulsd   %xmm6, %xmm7             /* gamma*pres */
    movapd  %xmm0, %xmm8
    divsd   %xmm7, %xmm8             /* z = dp/(gamma*pres) */

    movapd  %xmm11, %xmm9
    subsd   %xmm4, %xmm9             /* 0.85 - b */
    mulsd   %xmm12, %xmm9            /* a = (0.85-b)*10 */
    minsd   %xmm15, %xmm9            /* a = min(a,1.0) */
    xorpd   %xmm4, %xmm4
    maxsd   %xmm4, %xmm9             /* a = max(a,0.0) */

    leaq    (,%r9,8), %rdx
    movsd   8(%rsi,%rdx,7), %xmm1    /* Q(i+1,VELX) */
    leaq    (,%rcx,8), %rdx
    movsd   8(%rsi,%rdx,7), %xmm2    /* Q(i,VELX) */

    movapd  %xmm15, %xmm3            /* f = 1.0 default */

    comisd  %xmm2, %xmm1
    jae     .Lstore                  /* if velx(i+1) >= velx(i), skip branch */

    movapd  %xmm13, %xmm4
    subsd   %xmm8, %xmm4             /* 0.75 - z */
    mulsd   %xmm14, %xmm4            /* fz = (0.75-z)*2 */
    minsd   %xmm15, %xmm4            /* fz = min(fz,1.0) */

    movapd  %xmm9, %xmm3
    maxsd   %xmm4, %xmm3             /* f = max(a, fz) */

.Lstore:
    minsd   %xmm15, %xmm3            /* f = min(f, 1.0) */
    movsd   %xmm3, (%r13,%rax,8)     /* flat[i] = f */

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Lc_absmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
    .align 8
.Lc_eps:
    .double 1e-99
.Lc_b_hi:
    .double 0.85
.Lc_b_inv:
    .double 10.0
.Lc_z_hi:
    .double 0.75
.Lc_z_inv:
    .double 2.0
.Lc_one:
    .double 1.0
