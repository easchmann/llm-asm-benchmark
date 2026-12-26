/* x86-64 GNU assembler (AT&T syntax), SysV ABI
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * q layout: cell k (k = -3 .. n+2) occupies 7 doubles starting at
 *           q + (k+3)*56 bytes:
 *             +0  density
 *             +8  ux
 *             +16 uy
 *             +24 uz
 *             +32 pressure
 *             +40 gamma
 *             +48 internal energy
 *
 * Strategy: for j = -1 .. n compute the flattening factor f(j) that
 * only depends on cell j (and its +-2 neighbours), store it in a
 * temporary buffer of n+2 doubles, then for each i in 0..n-1 take
 * flat[i] = min(f(i-1), f(i), f(i+1)) by reading three consecutive
 * buffer entries.
 */

    .section .rodata
    .align 16
.Labs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .align 8
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lc010:
    .double 0.10
.Lc050:
    .double 0.50
.Lc1e99:
    .double 1e-99
.Lone:
    .double 1.0
.Lzero:
    .double 0.0

    .text
    .globl spark_flattening
    .type spark_flattening,@function
spark_flattening:
    push    %rbp
    mov     %rsp, %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15          /* n */
    mov     %rsi, %r12          /* q */
    mov     %rdx, %r13          /* flat */

    /* allocate buffer of (n+2) doubles, 16-byte aligned */
    lea     2(%r15), %rax
    shl     $3, %rax
    add     $15, %rax
    and     $-16, %rax
    sub     %rax, %rsp
    mov     %rsp, %r14          /* buffer base */

    /* ---- compute f(j) for j = -1 .. n, store at buffer[j+1] ---- */
    xor     %rcx, %rcx
.Lf_loop:
    mov     %rcx, %rax
    dec     %rax                /* rax = j = rcx - 1 */
    imul    $56, %rax, %rax
    lea     168(%r12,%rax), %r8 /* r8 = addr(j) = q + (j+3)*56 */

    /* d1 = |p(j+1) - p(j-1)| */
    movsd   88(%r8), %xmm0
    subsd   -24(%r8), %xmm0
    andpd   .Labs_mask(%rip), %xmm0

    /* d2 = |p(j+2) - p(j-2)| */
    movsd   144(%r8), %xmm1
    subsd   -80(%r8), %xmm1
    andpd   .Labs_mask(%rip), %xmm1

    /* denom = max(d2, 1e-99) */
    movsd   .Lc1e99(%rip), %xmm2
    maxsd   %xmm2, %xmm1

    /* beta = d1 / denom */
    movapd  %xmm0, %xmm3
    divsd   %xmm1, %xmm3

    /* z = d1 / (gamma(j) * p(j)) */
    movsd   40(%r8), %xmm4
    mulsd   32(%r8), %xmm4
    movapd  %xmm0, %xmm5
    divsd   %xmm4, %xmm5

    /* base f = clamp((0.85-beta)/0.10, 0, 1) */
    movsd   .Lc085(%rip), %xmm6
    subsd   %xmm3, %xmm6
    divsd   .Lc010(%rip), %xmm6
    minsd   .Lone(%rip), %xmm6
    maxsd   .Lzero(%rip), %xmm6

    /* if u(j+1) < u(j-1) -> f = max(f, clamp((0.75-z)/0.50,0,1))
       else f = 1.0 */
    movsd   64(%r8), %xmm9      /* u(j+1) */
    movsd   -48(%r8), %xmm10    /* u(j-1) */
    comisd  %xmm10, %xmm9
    jb      .Lless
    movsd   .Lone(%rip), %xmm6
    jmp     .Lstore_f
.Lless:
    movsd   .Lc075(%rip), %xmm11
    subsd   %xmm5, %xmm11
    divsd   .Lc050(%rip), %xmm11
    minsd   .Lone(%rip), %xmm11
    maxsd   .Lzero(%rip), %xmm11
    maxsd   %xmm11, %xmm6
.Lstore_f:
    movsd   %xmm6, (%r14,%rcx,8)

    inc     %rcx
    lea     2(%r15), %rax
    cmp     %rax, %rcx
    jl      .Lf_loop

    /* ---- flat[i] = min(buf[i], buf[i+1], buf[i+2]) ---- */
    xor     %rcx, %rcx
.Lflat_loop:
    cmp     %r15, %rcx
    jge     .Ldone
    movsd   (%r14,%rcx,8), %xmm0
    minsd   8(%r14,%rcx,8), %xmm0
    minsd   16(%r14,%rcx,8), %xmm0
    movsd   %xmm0, (%r13,%rcx,8)
    inc     %rcx
    jmp     .Lflat_loop

.Ldone:
    lea     -32(%rbp), %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret
    .size spark_flattening, . - spark_flattening
