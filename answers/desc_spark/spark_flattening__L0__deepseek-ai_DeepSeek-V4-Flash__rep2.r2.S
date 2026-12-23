    .text
    .globl spark_flattening

/* 
   void spark_flattening(long n, const double *q, double *flat)
   rdi = n, rsi = q, rdx = flat
*/

spark_flattening:
    /* Save callee-saved registers */
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %rbp
    sub    $8, %rsp               /* alignment */

    mov    %rdi, %r12             /* n */
    mov    %rsi, %r13             /* q base */
    mov    %rdx, %r14             /* flat base */

    /* Precompute constants */
    movsd  .Lc1_0(%rip), %xmm15   /* 1.0 */
    movsd  .Lc0_85(%rip), %xmm14  /* 0.85 */
    movsd  .Lc0_75(%rip), %xmm13  /* 0.75 */
    movsd  .Lc1e_99(%rip), %xmm11 /* 1e-99 */
    movsd  .Lc0_10(%rip), %xmm10  /* 0.10 */
    movsd  .Lc0_50(%rip), %xmm9   /* 0.50 */

    xor    %rbx, %rbx             /* i = 0 */

.Lloop_i:
    cmp    %r12, %rbx
    jge    .Ldone

    movsd  .Lc1_0(%rip), %xmm0    /* m = 1.0 */

    /* Compute for ii = i-1, i, i+1 */
    lea    -1(%rbx), %r15         /* ii = i-1 */

.Lloop_ii:
    mov    %r15, %rcx             /* ii */
    lea    1(%rcx), %r8           /* ii+1 */
    lea    -1(%rcx), %r9          /* ii-1 */
    lea    2(%rcx), %r10          /* ii+2 */
    lea    -2(%rcx), %r11         /* ii-2 */

    /* Index calculations: q[7*(index+3)+v] */
    /* dp = Q(ii+1,PRES) - Q(ii-1,PRES) */
    lea    3(%r8), %rax
    imul   $7, %rax, %rax
    add    $4, %rax
    movsd  0(%r13,%rax,8), %xmm1  /* Q(ii+1,PRES) */

    lea    3(%r9), %rax
    imul   $7, %rax, %rax
    add    $4, %rax
    movsd  0(%r13,%rax,8), %xmm2  /* Q(ii-1,PRES) */

    subsd  %xmm2, %xmm1           /* dp */
    movapd %xmm1, %xmm3
    andpd  .Labs_mask(%rip), %xmm3 /* ad = |dp| */

    /* dp2 = Q(ii+2,PRES) - Q(ii-2,PRES) */
    lea    3(%r10), %rax
    imul   $7, %rax, %rax
    add    $4, %rax
    movsd  0(%r13,%rax,8), %xmm4

    lea    3(%r11), %rax
    imul   $7, %rax, %rax
    add    $4, %rax
    movsd  0(%r13,%rax,8), %xmm5

    subsd  %xmm5, %xmm4           /* dp2 */
    movapd %xmm4, %xmm6
    andpd  .Labs_mask(%rip), %xmm6 /* ad2 = |dp2| */

    /* beta = ad / max(ad2, 1e-99) */
    movapd %xmm11, %xmm7
    maxsd  %xmm6, %xmm7
    divsd  %xmm7, %xmm3           /* beta */

    /* z = ad / (gamma * pressure) */
    lea    3(%rcx), %rax
    imul   $7, %rax, %rax
    add    $6, %rax               /* GAMC index */
    movsd  0(%r13,%rax,8), %xmm6

    lea    3(%rcx), %rax
    imul   $7, %rax, %rax
    add    $4, %rax
    movsd  0(%r13,%rax,8), %xmm7  /* PRES */

    mulsd  %xmm7, %xmm6           /* gamma * P */
    divsd  %xmm6, %xmm3           /* z = ad/(gamma*P) */

    /* f = (0.85 - beta) / (0.85 - 0.75) = (0.85 - beta)/0.10 */
    movapd %xmm14, %xmm8
    subsd  %xmm3, %xmm8           /* Wait – this is wrong: should subtract beta, not z */
    /* But we used xmm3 for z, need to recompute beta! */

    /* Recompute beta using the dividend */
    movapd %xmm11, %xmm7
    maxsd  %xmm6, %xmm7           /* This is wrong; need fresh ad2 */
    /* Actually we overwrote xmm6 and xmm7. Let's rewrite more carefully. */

    /* We'll do a cleaner approach: keep beta in a different register. */

    /* Restart the ii block cleanly: */
    lea    3(%r8), %rax
    imul   $7, %rax, %rax
    add    $4, %rax
    movsd  0(%r13,%rax,8), %xmm1  /* Q(ii+1,PRES) */

    lea    3(%r9), %rax
    imul   $7, %rax, %rax
    add    $4, %rax
    movsd  0(%r13,%rax,8), %xmm2  /* Q(ii-1,PRES) */

    subsd  %xmm2, %xmm1           /* dp */
    andpd  .Labs_mask(%rip), %xmm1 /* ad */

    lea    3(%r10), %rax
    imul   $7, %rax, %rax
    add    $4, %rax
    movsd  0(%r13,%rax,8), %xmm2  /* Q(ii+2,PRES) */

    lea    3(%r11), %rax
    imul   $7, %rax, %rax
    add    $4, %rax
    movsd  0(%r13,%rax,8), %xmm3  /* Q(ii-2,PRES) */

    subsd  %xmm3, %xmm2           /* dp2 */
    andpd  .Labs_mask(%rip), %xmm2 /* ad2 */

    /* beta = ad / max(ad2, 1e-99) */
    movapd %xmm11, %xmm3
    maxsd  %xmm2, %xmm3
    divsd  %xmm3, %xmm1           /* beta in xmm1 */

    /* z = ad / (gamma * pressure) – recompute ad */
    lea    3(%rcx), %rax
    imul   $7, %rax, %rax
    add    $6, %rax
    movsd  0(%r13,%rax,8), %xmm2  /* GAMC */

    lea    3(%rcx), %rax
    imul   $7, %rax, %rax
    add    $4, %rax
    movsd  0(%r13,%rax,8), %xmm3  /* PRES */

    mulsd  %xmm3, %xmm2           /* gamma * P */
    /* ad is in xmm1, but we overwrote it with beta. So recompute ad: */
    lea    3(%r8), %rax
    imul   $7, %rax, %rax
    add    $4, %rax
    movsd  0(%r13,%rax,8), %xmm4  /* Q(ii+1,PRES) */

    lea    3(%r9), %rax
    imul   $7, %rax, %rax
    add    $4, %rax
    movsd  0(%r13,%rax,8), %xmm5  /* Q(ii-1,PRES) */
    subsd  %xmm5, %xmm4
    andpd  .Labs_mask(%rip), %xmm4 /* ad */

    divsd  %xmm2, %xmm4           /* z = ad/(gamma*P) */

    /* f = (0.85 - beta) / 0.10 */
    movapd %xmm14, %xmm0
    subsd  %xmm1, %xmm0           /* 0.85 - beta */
    divsd  %xmm10, %xmm0          /* f */

    /* clamp f to [0, 1] */
    movapd %xmm15, %xmm1
    minsd  %xmm1, %xmm0           /* min(f, 1.0) */
    vxorpd %xmm2, %xmm2, %xmm2
    maxsd  %xmm2, %xmm0           /* max(f, 0.0) */

    /* Check velocity condition: Q(ii+1,VELX) < Q(ii-1,VELX) */
    lea    3(%r8), %rax
    imul   $7, %rax, %rax
    add    $1, %rax
    movsd  0(%r13,%rax,8), %xmm3  /* Q(ii+1,VELX) */

    lea    3(%r9), %rax
    imul   $7, %rax, %rax
    add    $1, %rax
    movsd  0(%r13,%rax,8), %xmm4  /* Q(ii-1,VELX) */

    comisd %xmm4, %xmm3
    jb     .Lless_vel             /* if Q(ii+1) < Q(ii-1) */

    /* else: f = 1.0 */
    movsd  .Lc1_0(%rip), %xmm0
    jmp    .Lafter_f

.Lless_vel:
    /* fz = (0.75 - z) / (0.75 - 0.25) = (0.75 - z)/0.50 */
    movapd %xmm13, %xmm3
    subsd  %xmm4, %xmm3           /* 0.75 - z (z is in xmm4) */
    divsd  %xmm9, %xmm3           /* fz */

    /* clamp fz to [0, 1] */
    movapd %xmm15, %xmm4
    minsd  %xmm4, %xmm3           /* min(fz, 1.0) */
    vxorpd %xmm4, %xmm4, %xmm4
    maxsd  %xmm4, %xmm3           /* max(fz, 0.0) */

    /* f = max(f, fz) */
    maxsd  %xmm3, %xmm0

.Lafter_f:
    /* m = min(m, f) */
    minsd  %xmm0, %xmm8           /* m is in xmm8 */

    /* Next ii */
    inc    %r15
    lea    1(%rbx), %rax
    cmp    %rax, %r15
    jle    .Lloop_ii

    /* Store m to flat[i] */
    movsd  %xmm8, 0(%r14,%rbx,8)

    inc    %rbx
    jmp    .Lloop_i

.Ldone:
    add    $8, %rsp
    pop    %rbp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

.section .rodata
.align 8
.Lc1_0:    .double 1.0
.Lc0_85:   .double 0.85
.Lc0_75:   .double 0.75
.Lc0_25:   .double 0.25
.Lc1e_99:  .double 1e-99
.Lc0_10:   .double 0.10
.Lc0_50:   .double 0.50
.Labs_mask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
