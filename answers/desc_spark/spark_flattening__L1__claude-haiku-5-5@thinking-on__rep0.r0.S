/* spark_flattening: scalar SSE2 implementation (GNU as, AT&T syntax) */

    .text
    .globl spark_flattening
    .type  spark_flattening, @function

/*
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * Register assignment:
 *   r12 = n, r13 = q, r14 = flat
 *   r15 = i (output cell index), rbx = j (neighbour cell index)
 *   rbp = inner-loop counter (3 iterations: j = i-1, i, i+1)
 *   rax = address of cell j's 7-double record: q + 56*(j+3)
 *
 * Cell record offsets (bytes): rho 0, u 8, v 16, w 24, p 32, gamma 40, e 48.
 * Relative to rax (= cell j), cell j+k field f lives at 56*k + f:
 *   p[j+1] = 88, p[j-1] = -24, p[j+2] = 144, p[j-2] = -80
 *   u[j+1] = 64, u[j-1] = -48, gamma[j] = 40, p[j] = 32
 *
 * Constants kept in registers:
 *   xmm7  = |.| sign-clear mask
 *   xmm8  = 0.85
 *   xmm9  = 0.85 - 0.75   (computed at run time, same IEEE result as C)
 *   xmm10 = 0.75
 *   xmm11 = 0.75 - 0.25
 *   xmm12 = 1.0
 *   xmm13 = 0.0
 *   xmm14 = 1e-99
 *   xmm15 = running m for the current i
 */
spark_flattening:
    test    %rdi, %rdi
    jle     .Lret

    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12              /* n     */
    mov     %rsi, %r13              /* q     */
    mov     %rdx, %r14              /* flat  */

    movabs  $0x7fffffffffffffff, %rcx
    movq    %rcx, %xmm7

    movsd   .LC085(%rip), %xmm8     /* 0.85 */
    movsd   .LC075(%rip), %xmm10    /* 0.75 */
    movapd  %xmm8, %xmm9
    subsd   %xmm10, %xmm9           /* 0.85 - 0.75 */
    movapd  %xmm10, %xmm11
    subsd   .LC025(%rip), %xmm11    /* 0.75 - 0.25 */
    movsd   .LC1(%rip), %xmm12      /* 1.0 */
    xorpd   %xmm13, %xmm13          /* 0.0 */
    movsd   .LCtiny(%rip), %xmm14   /* 1e-99 */

    xor     %r15d, %r15d            /* i = 0 */

.Lcell:
    movsd   .LC1(%rip), %xmm15      /* m = 1 */
    lea     -1(%r15), %rbx          /* j = i - 1 */
    mov     $3, %ebp

.Lneigh:
    /* rax = q + 56*(j+3) */
    mov     %rbx, %rax
    imulq   $56, %rax, %rax
    add     %r13, %rax
    add     $168, %rax

    /* d1 = |p[j+1] - p[j-1]| */
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    andpd   %xmm7, %xmm0

    /* d2 = |p[j+2] - p[j-2]| */
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    andpd   %xmm7, %xmm1

    /* beta = d1 / max(d2, 1e-99) */
    movapd  %xmm14, %xmm2
    maxsd   %xmm1, %xmm2
    movapd  %xmm0, %xmm3
    divsd   %xmm2, %xmm3            /* xmm3 = beta */

    /* f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75))) */
    movapd  %xmm8, %xmm4
    subsd   %xmm3, %xmm4
    divsd   %xmm9, %xmm4
    minsd   %xmm12, %xmm4
    maxsd   %xmm13, %xmm4           /* xmm4 = f */

    /* if u[j+1] < u[j-1]: f = max(f, min(1, (0.75 - z)/(0.75-0.25)))
       else:               f = 1 */
    movsd   64(%rax), %xmm5         /* u[j+1] */
    ucomisd -48(%rax), %xmm5        /* compare u[j+1] with u[j-1] */
    jae     .Lelse                  /* u[j+1] >= u[j-1] */

    /* z = d1 / (gamma[j] * p[j]) */
    movsd   40(%rax), %xmm5
    mulsd   32(%rax), %xmm5
    movapd  %xmm0, %xmm6
    divsd   %xmm5, %xmm6            /* xmm6 = z */

    /* g = max(0, min(1, (0.75 - z) / 0.5)) */
    movapd  %xmm10, %xmm5
    subsd   %xmm6, %xmm5
    divsd   %xmm11, %xmm5
    minsd   %xmm12, %xmm5
    maxsd   %xmm13, %xmm5

    maxsd   %xmm5, %xmm4            /* f = max(f, g) */
    jmp     .Lmin

.Lelse:
    movapd  %xmm12, %xmm4           /* f = 1 */

.Lmin:
    minsd   %xmm4, %xmm15           /* m = min(m, f) */

    inc     %rbx
    dec     %ebp
    jnz     .Lneigh

    /* flat[i] = m */
    movsd   %xmm15, (%r14,%r15,8)

    inc     %r15
    cmp     %r12, %r15
    jl      .Lcell

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
.Lret:
    ret

    .size   spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 3
.LC085:  .double 0.85
.LC075:  .double 0.75
.LC025:  .double 0.25
.LC1:    .double 1.0
.LCtiny: .double 1e-99

    .section .note.GNU-stack,"",@progbits
