/* spark_shockdetect: x86-64 AT&T syntax, SysV ABI */

.section .rodata
    .align 16
const_half:
    .double 0.5
    .align 16
const_negtenth:
    .double -0.1
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.text
.globl spark_shockdetect
.type spark_shockdetect,@function
spark_shockdetect:
    /* args: rdi = n, rsi = q, xmm0 = tiny, rdx = shock */

    movsd   %xmm0, %xmm15          /* keep tiny in xmm15 across the loop */
    movsd   const_half(%rip), %xmm12
    movsd   const_negtenth(%rip), %xmm13
    movapd  abs_mask(%rip), %xmm14

    xor     %r8, %r8               /* i = 0 */

.Lloop:
    cmp     %rdi, %r8
    jge     .Ldone

    mov     %r8, %rax
    imul    $56, %rax              /* byte offset of cell (i-1) = i*56 */
    lea     (%rsi,%rax), %rcx      /* pointer to cell i-1 */
    lea     56(%rcx), %r9          /* pointer to cell i   */
    lea     56(%r9), %r10          /* pointer to cell i+1 */

    /* ---- cell i-1 ---- */
    movsd   (%rcx), %xmm1          /* rho_m */
    movsd   32(%rcx), %xmm2        /* p_m   */
    movsd   40(%rcx), %xmm3        /* gamma_m */
    movsd   8(%rcx), %xmm4         /* u_m   */

    maxsd   %xmm15, %xmm1          /* max(rho_m, tiny) */
    mulsd   %xmm2, %xmm3           /* gamma_m * p_m */
    divsd   %xmm1, %xmm3           /* .../max(rho_m,tiny) */
    sqrtsd  %xmm3, %xmm3           /* c_m */

    /* ---- cell i ---- */
    movsd   (%r9), %xmm5           /* rho_0 */
    movsd   32(%r9), %xmm6         /* p_0   */
    movsd   40(%r9), %xmm7         /* gamma_0 */

    maxsd   %xmm15, %xmm5
    mulsd   %xmm6, %xmm7
    divsd   %xmm5, %xmm7
    sqrtsd  %xmm7, %xmm7           /* c_0 */

    /* ---- cell i+1 ---- */
    movsd   (%r10), %xmm8          /* rho_p */
    movsd   32(%r10), %xmm9        /* p_p   */
    movsd   40(%r10), %xmm10       /* gamma_p */
    movsd   8(%r10), %xmm11        /* u_p   */

    maxsd   %xmm15, %xmm8
    mulsd   %xmm9, %xmm10
    divsd   %xmm8, %xmm10
    sqrtsd  %xmm10, %xmm10         /* c_p */

    /* p_min = min(p_m, p_0, p_p) */
    movapd  %xmm2, %xmm0
    minsd   %xmm6, %xmm0
    minsd   %xmm9, %xmm0

    /* c_min = min(c_m, c_0, c_p) */
    movapd  %xmm3, %xmm1
    minsd   %xmm7, %xmm1
    minsd   %xmm10, %xmm1

    /* G = |0.5*(p_p - p_m)| */
    movapd  %xmm9, %xmm6
    subsd   %xmm2, %xmm6
    mulsd   %xmm12, %xmm6
    andpd   %xmm14, %xmm6

    /* threshG = 0.5 * p_min */
    mulsd   %xmm12, %xmm0

    /* D = 0.5*(u_p - u_m) */
    subsd   %xmm4, %xmm11
    mulsd   %xmm12, %xmm11

    /* threshD = -0.1 * c_min */
    mulsd   %xmm13, %xmm1

    xor     %eax, %eax
    ucomisd %xmm0, %xmm6           /* compare G vs threshG */
    jb      .Lzero                 /* G < threshG -> shock = 0 */
    ucomisd %xmm1, %xmm11          /* compare D vs threshD */
    ja      .Lzero                 /* D > threshD -> shock = 0 */
    mov     $1, %eax
.Lzero:
    mov     %rax, (%rdx,%r8,8)

    inc     %r8
    jmp     .Lloop

.Ldone:
    ret
.size spark_shockdetect, .-spark_shockdetect
