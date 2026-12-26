/* spark_shockdetect: mark shock cells */
    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

spark_shockdetect:
    /* Registers:
       rdi = n
       rsi = q
       rdx = tiny (double)
       rcx = shock (long*)
    */

    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp

    /* Save n and pointers */
    mov    %rdi, %r12          /* n */
    mov    %rsi, %r13          /* q */
    mov    %rcx, %r14          /* shock */

    /* tiny in xmm4 (or use memory) */
    movsd  %xmm0, %xmm4        /* tiny parameter is in xmm0 (per SysV) */

    /* use xmm5 for 0.5, xmm6 for 0.1, xmm7 for 1.0 */
    movsd  .Lhalf(%rip), %xmm5        /* 0.5 */
    movsd  .Ltenth(%rip), %xmm6       /* 0.1 */
    movsd  .Lone(%rip), %xmm7         /* 1.0 */

    /* Loop over i from 0 to n-1 */
    xor    %ebp, %ebp          /* i = 0 */
.Lloop:
    cmp    %r12, %rbp
    jae    .Ldone

    /* Compute cell indices:
       i-1 => idx_prev = (i)*7 (since cell i-1 is at q[7*((i-1)+1)] = q[7*i])
       i   => idx_cur  = (i+1)*7
       i+1 => idx_next = (i+2)*7
    */
    mov    %rbp, %rax
    imul   $7, %rax, %r8      /* rax = 7*i (prev cell start) */
    lea    7(%r8), %r9        /* r9 = 7*(i+1)  (cur cell start) */
    lea    14(%r8), %r10      /* r10 = 7*(i+2) (next cell start) */

    /* Load pressures: p_prev, p_cur, p_next */
    movsd  4(%r13,%r8,8), %xmm0    /* p_prev */
    movsd  4(%r13,%r9,8), %xmm1    /* p_cur */
    movsd  4(%r13,%r10,8), %xmm2   /* p_next */

    /* Condition 1: |p_next - p_prev| >= 0.5 * min(p_prev,p_cur,p_next) */
    subsd  %xmm0, %xmm2       /* xmm2 = p_next - p_prev */
    movapd %xmm2, %xmm3
    andpd  .Labsmask(%rip), %xmm3   /* |p_next - p_prev| */

    /* Find min(p_prev, p_cur, p_next) */
    movapd %xmm0, %xmm8
    minpd  %xmm1, %xmm8
    minpd  %xmm2, %xmm8

    mulsd  %xmm5, %xmm8       /* 0.5 * min */
    comisd %xmm8, %xmm3
    jb     .Lnotshock         /* if |diff| < 0.5*min -> false */

    /* Load density, gamma for sound speed */
    /* sound speed = sqrt(gamma * p / rho), with rho = max(density, tiny) */
    /* We'll compute for all three cells */

    /* cell i-1: density at offset 0, gamma at offset 5 */
    movsd  (%r13,%r8,8), %xmm0    /* rho_prev */
    movsd  5(%r13,%r8,8), %xmm1   /* gamma_prev */
    movsd  4(%r13,%r8,8), %xmm2   /* p_prev */

    /* max(rho, tiny) */
    comisd %xmm4, %xmm0
    jae    .Lskip_prev
    movaps %xmm4, %xmm0
.Lskip_prev:

    mulsd  %xmm1, %xmm2       /* gamma * p */
    divsd  %xmm0, %xmm2       /* gamma*p/rho */
    sqrtsd %xmm2, %xmm8       /* c_prev */

    /* cell i: density, gamma, pressure */
    movsd  (%r13,%r9,8), %xmm0
    movsd  5(%r13,%r9,8), %xmm1
    movsd  4(%r13,%r9,8), %xmm2
    comisd %xmm4, %xmm0
    jae    .Lskip_cur
    movaps %xmm4, %xmm0
.Lskip_cur:
    mulsd  %xmm1, %xmm2
    divsd  %xmm0, %xmm2
    sqrtsd %xmm2, %xmm9       /* c_cur */

    /* cell i+1 */
    movsd  (%r13,%r10,8), %xmm0
    movsd  5(%r13,%r10,8), %xmm1
    movsd  4(%r13,%r10,8), %xmm2
    comisd %xmm4, %xmm0
    jae    .Lskip_next
    movaps %xmm4, %xmm0
.Lskip_next:
    mulsd  %xmm1, %xmm2
    divsd  %xmm0, %xmm2
    sqrtsd %xmm2, %xmm10      /* c_next */

    /* min c among three */
    movapd %xmm8, %xmm0
    minpd  %xmm9, %xmm0
    minpd  %xmm10, %xmm0

    /* half velocity diff: 0.5 * (u_next - u_prev) */
    movsd  1(%r13,%r8,8), %xmm1    /* u_prev */
    movsd  1(%r13,%r10,8), %xmm2    /* u_next */
    subsd  %xmm1, %xmm2
    mulsd  %xmm5, %xmm2      /* 0.5 * diff */

    /* condition 2: 0.5*diff <= -0.1 * min_c */
    mulsd  %xmm6, %xmm0      /* -0.1 * min_c? wait: mulsd by 0.1 gives positive. We need negative */
    /* change sign: use xorpd sign bit */
    movapd %xmm0, %xmm3
    xorpd  .Lsignbit(%rip), %xmm3   /* negative */
    comisd %xmm3, %xmm2
    jg     .Lnotshock        /* if 0.5*diff > -0.1*min_c -> false */

    /* both conditions hold -> shock[i]=1 */
    movq   $1, (%r14,%rbp,8)
    jmp    .Lnext

.Lnotshock:
    movq   $0, (%r14,%rbp,8)

.Lnext:
    inc    %rbp
    jmp    .Lloop

.Ldone:
    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .section .rodata
.Lhalf:    .double 0.5
.Ltenth:   .double 0.1
.Lone:     .double 1.0
.Labsmask: .quad 0x7fffffffffffffff
.Lsignbit: .quad 0x8000000000000000

    .size spark_shockdetect, .-spark_shockdetect
