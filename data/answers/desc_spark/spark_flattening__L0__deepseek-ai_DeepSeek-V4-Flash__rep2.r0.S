/* spark_flattening.S */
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
    vbroadcastsd .Lc1_0(%rip), %ymm15   /* 1.0 */
    vbroadcastsd .Lc0_85(%rip), %ymm14  /* 0.85 */
    vbroadcastsd .Lc0_75(%rip), %ymm13  /* 0.75 */
    vbroadcastsd .Lc0_25(%rip), %ymm12  /* 0.25 */
    vbroadcastsd .Lc1e_99(%rip), %ymm11 /* 1e-99 */

    xor    %rbx, %rbx             /* i = 0 */

.Lloop_i:
    cmp    %r12, %rbx
    jge    .Ldone

    mov    $1.0, %xmm0            /* m = 1.0 */

    /* Compute for ii = i-1, i, i+1 */
    lea    -1(%rbx), %rax         /* ii = i-1 */
    mov    %rax, %r15             /* store ii for loop */

.Lloop_ii:
    mov    %r15, %rcx
    sub    $1, %rcx               /* ii-1 */
    add    $2, %rcx               /* ii+1 */
    /* Wait: we need ii+1 and ii-1 properly */
    mov    %r15, %rcx             /* ii */
    lea    1(%rcx), %r8           /* ii+1 */
    lea    -1(%rcx), %r9          /* ii-1 */
    lea    2(%rcx), %r10          /* ii+2 */
    lea    -2(%rcx), %r11         /* ii-2 */

    /* Index calculations: q[7*(index+3)+v] */
    /* For pressure (v=4) */
    mov    %r8, %rax
    add    $3, %rax
    imul   $7, %rax, %rax
    add    $4, %rax
    movsd  0(%r13,%rax,8), %xmm1  /* Q(ii+1,PRES) */

    mov    %r9, %rax
    add    $3, %rax
    imul   $7, %rax, %rax
    add    $4, %rax
    movsd  0(%r13,%rax,8), %xmm2  /* Q(ii-1,PRES) */

    subsd  %xmm2, %xmm1           /* dp */
    movapd %xmm1, %xmm3
    andpd  .Labs_mask(%rip), %xmm3 /* ad = |dp| */

    /* dp2 */
    mov    %r10, %rax
    add    $3, %rax
    imul   $7, %rax, %rax
    add    $4, %rax
    movsd  0(%r13,%rax,8), %xmm4

    mov    %r11, %rax
    add    $3, %rax
    imul   $7, %rax, %rax
    add    $4, %rax
    movsd  0(%r13,%rax,8), %xmm5

    subsd  %xmm5, %xmm4           /* dp2 */
    movapd %xmm4, %xmm6
    andpd  .Labs_mask(%rip), %xmm6 /* ad2 = |dp2| */

    /* beta = ad / max(ad2, 1e-99) */
    maxsd  %xmm11, %xmm6
    divsd  %xmm6, %xmm3           /* beta */

    /* z = ad / (gamma * pressure) */
    mov    %rcx, %rax
    add    $3, %rax
    imul   $7, %rax, %rax
    add    $6, %rax               /* GAMC index */
    movsd  0(%r13,%rax,8), %xmm6

    mov    %rcx, %rax
    add    $3, %rax
    imul   $7, %rax, %rax
    add    $4, %rax
    movsd  0(%r13,%rax,8), %xmm7  /* PRES */

    mulsd  %xmm7, %xmm6
    divsd  %xmm6, %xmm3           /* z = ad/(gamma*P) */

    /* f = (0.85 - beta) / (0.85 - 0.75) = (0.85 - beta)/0.10 */
    movapd %xmm14, %xmm8
    subsd  %xmm3, %xmm8           /* 0.85 - beta */
    divsd  .Lc0_10(%rip), %xmm8   /* f */

    /* clamp f to [0,1] */
    minpd  %xmm15, %xmm8
    maxpd  %xmm12, %xmm8          /* max with 0.0, note 0.25 in ymm12 but we use scalar maxsd */

    /* Actually need max with 0.0, but 0.25 is wrong — load 0.0 separately */
    vxorpd %xmm9, %xmm9, %xmm9
    maxsd  %xmm9, %xmm8

    /* Check velocity condition */
    /* Q(ii+1,VELX) vs Q(ii-1,VELX) */
    mov    %r8, %rax
    add    $3, %rax
    imul   $7, %rax, %rax
    add    $1, %rax
    movsd  0(%r13,%rax,8), %xmm9

    mov    %r9, %rax
    add    $3, %rax
    imul   $7, %rax, %rax
    add    $1, %rax
    movsd  0(%r13,%rax,8), %xmm10

    comisd %xmm10, %xmm9
    jb     .Lless_vel             /* if Q(ii+1) < Q(ii-1) */

    /* else: f = 1.0 */
    movsd  %xmm15, %xmm8
    jmp    .Lafter_f

.Lless_vel:
    /* fz = (0.75 - z) / (0.75 - 0.25) = (0.75 - z)/0.50 */
    movapd %xmm13, %xmm9
    subsd  %xmm3, %xmm9           /* 0.75 - z */
    divsd  .Lc0_50(%rip), %xmm9   /* fz */

    /* clamp fz to [0,1] */
    minpd  %xmm15, %xmm9
    vxorpd %xmm10, %xmm10, %xmm10
    maxsd  %xmm10, %xmm9

    /* f = max(f, fz) */
    maxsd  %xmm9, %xmm8

.Lafter_f:
    /* m = min(m, f) */
    minsd  %xmm8, %xmm0

    /* Next ii */
    inc    %r15
    cmp    %rbx, %r15            /* ii <= i+1 ? */
    lea    1(%rbx), %rax
    cmp    %rax, %r15
    jle    .Lloop_ii

    /* Store m to flat[i] */
    movsd  %xmm0, 0(%r14,%rbx,8)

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
