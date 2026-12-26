    .text
    .globl  spark_flattening
    .type   spark_flattening, @function

/* Compute f_j for the cell whose 7-double slot starts at %rax
   (i.e. %rax = q + 56*(j+3)). Result in %xmm0.
   Clobbers %xmm1-%xmm5. Constants in %xmm9-%xmm15 are preserved. */
.macro FCOMP
    movsd   88(%rax), %xmm1       /* p_{j+1} */
    subsd   -24(%rax), %xmm1      /* p_{j+1} - p_{j-1} */
    andpd   %xmm9, %xmm1          /* d1 = Delta p_j */
    movsd   144(%rax), %xmm2      /* p_{j+2} */
    subsd   -80(%rax), %xmm2      /* p_{j+2} - p_{j-2} */
    andpd   %xmm9, %xmm2          /* |p_{j+2}-p_{j-2}| */
    maxsd   %xmm10, %xmm2         /* max(eta, ...) */
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3          /* b_j */
    movapd  %xmm11, %xmm4         /* 0.85 */
    subsd   %xmm3, %xmm4          /* 0.85 - b_j */
    divsd   %xmm14, %xmm4         /* / (0.85-0.75) */
    minsd   %xmm13, %xmm4         /* min(1, ...) */
    maxsd   %xmm15, %xmm4         /* a_j = max(0, ...) */
    movsd   64(%rax), %xmm5       /* u_{j+1} */
    cmpltsd -48(%rax), %xmm5      /* mask = (u_{j+1} < u_{j-1}) */
    movsd   40(%rax), %xmm2       /* gamma_j */
    mulsd   32(%rax), %xmm2       /* gamma_j * p_j */
    movapd  %xmm1, %xmm3
    divsd   %xmm2, %xmm3          /* Z_j */
    movapd  %xmm12, %xmm0         /* 0.75 */
    subsd   %xmm3, %xmm0          /* 0.75 - Z_j */
    addsd   %xmm0, %xmm0          /* / (0.75-0.25) == *2 */
    minsd   %xmm13, %xmm0         /* min(1, ...) */
    maxsd   %xmm4, %xmm0          /* max(a_j, ...) */
    andpd   %xmm5, %xmm0          /* keep where mask set */
    andnpd  %xmm13, %xmm5         /* ~mask & 1.0 */
    orpd    %xmm5, %xmm0          /* f_j = mask ? ... : 1.0 */
.endm

spark_flattening:
    movsd   .LC_abs(%rip), %xmm9
    movsd   .LC_eta(%rip), %xmm10
    movsd   .LC_085(%rip), %xmm11
    movsd   .LC_075(%rip), %xmm12
    movsd   .LC_one(%rip), %xmm13
    movsd   .LC_den(%rip), %xmm14
    xorpd   %xmm15, %xmm15

    leaq    112(%rsi), %rax       /* cell j = -1 */
    FCOMP
    movapd  %xmm0, %xmm7          /* f_{i-1} */
    leaq    168(%rsi), %rax       /* cell j = 0 */
    FCOMP
    movapd  %xmm0, %xmm8          /* f_i */
    leaq    224(%rsi), %rax       /* cell j = 1 (i.e. i+1 for i=0) */
    xorl    %ecx, %ecx
.Lloop:
    FCOMP                         /* f_{i+1} */
    movapd  %xmm7, %xmm1
    minsd   %xmm8, %xmm1
    minsd   %xmm0, %xmm1          /* min(f_{i-1}, f_i, f_{i+1}) */
    movsd   %xmm1, (%rdx,%rcx,8)  /* flat[i] */
    movapd  %xmm8, %xmm7
    movapd  %xmm0, %xmm8
    addq    $56, %rax
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop
    ret
    .size   spark_flattening, .-spark_flattening

    .section .rodata
    .align 8
.LC_abs: .quad   0x7fffffffffffffff
.LC_eta: .double 1e-99
.LC_085: .double 0.85
.LC_075: .double 0.75
.LC_one: .double 1.0
.LC_den: .double 0.09999999999999998   /* (0.85-0.75) as a double */
