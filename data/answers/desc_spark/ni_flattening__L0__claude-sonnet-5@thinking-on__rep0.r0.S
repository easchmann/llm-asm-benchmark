/* ni_flattening: x86-64 SysV, AT&T syntax
 *
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * #define G 2
 * #define Q(i, v) q[7 * ((i) + G) + (v)]
 * enum { DENS, VELX, VELY, VELZ, PRES, GAMC, RHOE };
 *
 * Per-cell size = 7 doubles = 56 bytes.
 * Pointer to Q(i,0) for current i is kept in %r10, advanced by 56 each
 * iteration.  Byte offsets relative to that pointer:
 *   Q(i-2,PRES) = -80   Q(i-1,PRES) = -24
 *   Q(i  ,PRES) =  32   Q(i  ,GAMC) =  40   Q(i,VELX) = 8
 *   Q(i+1,PRES) =  88   Q(i+1,VELX) =  64
 *   Q(i+2,PRES) = 144
 */

    .section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .align 8
c_tiny:
    .double 1e-99
c_085:
    .double 0.85
c_010:
    .double 0.10
c_075:
    .double 0.75
c_050:
    .double 0.50
c_1:
    .double 1.0
c_0:
    .double 0.0

    .text
    .globl ni_flattening
    .type ni_flattening,@function
ni_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    leaq    112(%rsi), %r10      /* r10 -> Q(0,0) */
    xorq    %rax, %rax           /* i = 0 */

.Lloop:
    cmpq    %rdi, %rax
    jge     .Ldone

    /* dp = |Q(i+1,PRES) - Q(i-1,PRES)| */
    movsd   88(%r10), %xmm0
    movsd   -24(%r10), %xmm1
    subsd   %xmm1, %xmm0
    movapd  abs_mask(%rip), %xmm15
    andpd   %xmm15, %xmm0
    movapd  %xmm0, %xmm2         /* xmm2 = dp */

    /* dp2 = max(|Q(i+2,PRES)-Q(i-2,PRES)|, tiny) */
    movsd   144(%r10), %xmm0
    movsd   -80(%r10), %xmm1
    subsd   %xmm1, %xmm0
    andpd   %xmm15, %xmm0
    movsd   c_tiny(%rip), %xmm1
    maxsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm3         /* xmm3 = dp2 */

    /* b = dp / dp2 */
    movapd  %xmm2, %xmm4
    divsd   %xmm3, %xmm4         /* xmm4 = b */

    /* z = dp / (gamc * pres) */
    movsd   40(%r10), %xmm0      /* gamc */
    movsd   32(%r10), %xmm1      /* pres */
    mulsd   %xmm1, %xmm0         /* gamc*pres */
    movapd  %xmm2, %xmm5
    divsd   %xmm0, %xmm5         /* xmm5 = z */

    /* a = clamp((0.85 - b)/0.10, 0, 1) */
    movsd   c_085(%rip), %xmm6
    subsd   %xmm4, %xmm6
    movsd   c_010(%rip), %xmm0
    divsd   %xmm0, %xmm6
    movsd   c_1(%rip), %xmm0
    minsd   %xmm0, %xmm6
    movsd   c_0(%rip), %xmm0
    maxsd   %xmm0, %xmm6         /* xmm6 = a */

    /* default f = 1.0 */
    movsd   c_1(%rip), %xmm7

    /* if Q(i+1,VELX) < Q(i,VELX) */
    movsd   64(%r10), %xmm0      /* velx_ip1 */
    movsd   8(%r10), %xmm1       /* velx_i   */
    comisd  %xmm1, %xmm0         /* CF=1 iff velx_ip1 < velx_i */
    jb      .Lupdate
    jmp     .Lstore

.Lupdate:
    /* fz = min((0.75 - z)/0.50, 1.0) */
    movsd   c_075(%rip), %xmm8
    subsd   %xmm5, %xmm8
    movsd   c_050(%rip), %xmm9
    divsd   %xmm9, %xmm8
    movsd   c_1(%rip), %xmm9
    minsd   %xmm9, %xmm8         /* xmm8 = fz */

    /* f = max(a, fz) */
    movapd  %xmm6, %xmm7
    maxsd   %xmm8, %xmm7

.Lstore:
    movsd   c_1(%rip), %xmm0
    minsd   %xmm0, %xmm7         /* f = min(f, 1.0) */
    movsd   %xmm7, (%rdx,%rax,8)

    addq    $56, %r10
    incq    %rax
    jmp     .Lloop

.Ldone:
    ret
    .size ni_flattening, .-ni_flattening
