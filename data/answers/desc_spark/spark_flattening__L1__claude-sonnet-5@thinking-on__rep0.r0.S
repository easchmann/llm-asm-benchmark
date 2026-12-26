/* spark_flattening: flattening coefficient computation
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * q layout: cell m (m = -3 .. n+2) occupies 7 consecutive doubles
 *   starting at q + 7*(m+3):
 *     0 density, 1 x-vel, 2 y-vel, 3 z-vel, 4 pressure, 5 gamma, 6 energy
 *
 * Algorithm (per cell i, combining j = i-1, i, i+1):
 *   for each j we compute a single scalar f(j); then
 *   flat[i] = min(f(i-1), f(i), f(i+1))
 * We compute f(j) for all needed j once into a temporary buffer,
 * then take the running min of three neighbouring values.
 */

    .section .rodata
    .align 16
ABS_MASK:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

    .align 8
EPS:
    .double 1e-99
C085:
    .double 0.85
C075:
    .double 0.75
C010:
    .double 0.10
C050:
    .double 0.50
C1:
    .double 1.0

    .text
    .globl spark_flattening
    .type spark_flattening,@function
spark_flattening:
    /* rdi = n, rsi = q, rdx = flat */

    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rsp, %rbx        /* save rsp (after pushes) for later restore */

    mov  %rdi, %r12        /* r12 = n            */
    mov  %rsi, %r13        /* r13 = q            */
    mov  %rdx, %r14        /* r14 = flat         */

    /* allocate (n+2) doubles on the stack for the per-j flattening value */
    mov  %r12, %rax
    add  $2, %rax
    mov  %rax, %r8         /* r8 = n+2  (loop bound for first loop) */
    shl  $3, %rax          /* bytes = (n+2)*8 */
    add  $15, %rax
    and  $-16, %rax
    sub  %rax, %rsp
    mov  %rsp, %r15        /* r15 = base of temp array F[0..n+1], F[k] <-> j = k-1 */

    /* ---- first loop: compute F[k] for k = 0 .. n+1 (j = k-1) ---- */
    xor  %rcx, %rcx         /* rcx = k */
.Lloop1:
    cmp  %r8, %rcx
    jge  .Lloop1_end

    /* cell offset (in bytes) of cell j (field 0): (j+3)*56 = (k+2)*56 */
    lea  2(%rcx), %r10
    imul $56, %r10
    lea  (%r13,%r10,1), %r11   /* r11 -> field0 of cell j */

    /* d1 = |p[j+1] - p[j-1]| */
    movsd 88(%r11), %xmm0
    subsd -24(%r11), %xmm0
    andpd ABS_MASK(%rip), %xmm0

    /* d2 = |p[j+2] - p[j-2]| */
    movsd 144(%r11), %xmm1
    subsd -80(%r11), %xmm1
    andpd ABS_MASK(%rip), %xmm1

    /* max(d2, eps) */
    maxsd EPS(%rip), %xmm1

    /* beta = d1 / max(d2,eps) */
    movsd %xmm0, %xmm2
    divsd %xmm1, %xmm2

    /* gamma_j * p_j */
    movsd 40(%r11), %xmm3
    mulsd 32(%r11), %xmm3

    /* z = d1 / (gamma_j * p_j) */
    movsd %xmm0, %xmm4
    divsd %xmm3, %xmm4

    /* f1 = clamp((0.85 - beta) / 0.1, 0, 1) */
    movsd C085(%rip), %xmm5
    subsd %xmm2, %xmm5
    divsd C010(%rip), %xmm5
    xorpd %xmm6, %xmm6
    maxsd %xmm6, %xmm5
    minsd C1(%rip), %xmm5

    /* compare u[j+1] vs u[j-1] */
    movsd 64(%r11), %xmm6
    comisd -48(%r11), %xmm6
    jb   .Lcase_lt

    /* else: f = 1 */
    movsd C1(%rip), %xmm5
    jmp  .Lstore_f

.Lcase_lt:
    /* f2 = clamp((0.75 - z) / 0.5, 0, 1) */
    movsd C075(%rip), %xmm6
    subsd %xmm4, %xmm6
    divsd C050(%rip), %xmm6
    xorpd %xmm7, %xmm7
    maxsd %xmm7, %xmm6
    minsd C1(%rip), %xmm6

    /* f = max(f1, f2) */
    maxsd %xmm6, %xmm5

.Lstore_f:
    movsd %xmm5, (%r15,%rcx,8)

    inc  %rcx
    jmp  .Lloop1
.Lloop1_end:

    /* ---- second loop: flat[i] = min(F[i], F[i+1], F[i+2]) for i=0..n-1 ---- */
    xor  %rcx, %rcx
.Lloop2:
    cmp  %r12, %rcx
    jge  .Lloop2_end

    movsd (%r15,%rcx,8), %xmm0
    movsd 8(%r15,%rcx,8), %xmm1
    movsd 16(%r15,%rcx,8), %xmm2
    minsd %xmm1, %xmm0
    minsd %xmm2, %xmm0
    movsd %xmm0, (%r14,%rcx,8)

    inc  %rcx
    jmp  .Lloop2
.Lloop2_end:

    mov  %rbx, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size spark_flattening, . - spark_flattening
