/* ni_flattening.S - x86-64 SSE2 scalar implementation */
.section .rodata
.align 16
abs_mask:       .quad 0x7FFFFFFFFFFFFFFF
c_1e_99:        .double 1e-99
c_0p85:         .double 0.85
c_10:           .double 10.0
c_0p75:         .double 0.75
c_2:            .double 2.0
c_1:            .double 1.0
c_0:            .double 0.0

.section .text
.global ni_flattening
.type ni_flattening, @function
ni_flattening:
    /* Arguments: rdi = n, rsi = q, rdx = flat */
    push    %rbx                    /* preserve callee-saved */
    
    mov     %rdi, %rcx              /* rcx = n (loop counter) */
    test    %rcx, %rcx
    jz      2f                      /* if n==0, return (but n>=1 per spec) */

    /* Load constants into xmm registers */
    movsd   abs_mask(%rip), %xmm8
    movsd   c_1e_99(%rip), %xmm9
    movsd   c_0p85(%rip), %xmm10
    movsd   c_10(%rip), %xmm11
    movsd   c_0p75(%rip), %xmm12
    movsd   c_2(%rip), %xmm13
    movsd   c_1(%rip), %xmm14
    movsd   c_0(%rip), %xmm15

    /* Base pointer for cell 0 density: q + 14*8 = q + 112 */
    lea     112(%rsi), %rax         /* %rax = density pointer for current cell */
    mov     %rdx, %rbx              /* %rbx = flat pointer */

1:  /* Load all required values for cell i */
    /* Offsets from density pointer (%rax): */
    /* p_im2: -80, p_im1: -24, p_i: 32, p_ip1: 88, p_ip2: 144 */
    /* gamma: 40, velx_i: 8, velx_ip1: 64 */

    movsd   -80(%rax), %xmm0        /* p_im2 */
    movsd   -24(%rax), %xmm1        /* p_im1 (later reused for a) */
    movsd   88(%rax), %xmm2         /* p_ip1 */
    movsd   144(%rax), %xmm3        /* p_ip2 */
    movsd   40(%rax), %xmm5         /* gamma */
    movsd   32(%rax), %xmm6         /* p_i */
    movsd   8(%rax), %xmm7          /* velx_i */
    movsd   64(%rax), %xmm4         /* velx_ip1 */

    /* dp = p_ip1 - p_im1 */
    subsd   %xmm1, %xmm2            /* xmm2 = dp */
    /* dp2 = p_ip2 - p_im2 */
    subsd   %xmm0, %xmm3            /* xmm3 = dp2 */

    /* fabs */
    andpd   %xmm8, %xmm2            /* dp = |dp| */
    andpd   %xmm8, %xmm3            /* dp2 = |dp2| */

    /* dp2 = max(dp2, 1e-99) */
    maxsd   %xmm9, %xmm3

    /* Save dp for z calculation */
    movsd   %xmm2, %xmm0            /* xmm0 = dp */

    /* b = dp / dp2 */
    divsd   %xmm3, %xmm2            /* xmm2 = b */

    /* gamma * p_i */
    mulsd   %xmm6, %xmm5            /* xmm5 = gamma * p_i */

    /* z = dp / (gamma * p_i) */
    divsd   %xmm5, %xmm0            /* xmm0 = z */

    /* a = (0.85 - b) * 10 */
    movsd   %xmm10, %xmm1           /* 0.85 */
    subsd   %xmm2, %xmm1            /* 0.85 - b */
    mulsd   %xmm11, %xmm1           /* a = (0.85 - b) * 10 */

    /* clamp a to [0, 1] */
    maxsd   %xmm15, %xmm1           /* max(a, 0) */
    minsd   %xmm14, %xmm1           /* min(a, 1) -> a in xmm1 */

    /* if (velx_ip1 < velx_i) i.e. velx_i > velx_ip1 */
    ucomisd %xmm4, %xmm7            /* compare velx_i (xmm7) and velx_ip1 (xmm4) */
    jbe     3f                      /* if velx_i <= velx_ip1, skip fz */

    /* fz = (0.75 - z) * 2 */
    movsd   %xmm12, %xmm5           /* 0.75 */
    subsd   %xmm0, %xmm5            /* 0.75 - z */
    mulsd   %xmm13, %xmm5           /* * 2 */
    minsd   %xmm14, %xmm5           /* min(fz, 1) */
    maxsd   %xmm1, %xmm5            /* f = max(a, fz) */
    minsd   %xmm14, %xmm5           /* f = min(f, 1) */
    jmp     4f

3:  /* condition false: f = 1.0 */
    movsd   %xmm14, %xmm5           /* f = 1.0 */

4:  /* Store result */
    movsd   %xmm5, (%rbx)

    /* Next cell */
    add     $56, %rax               /* density pointer += 7*8 */
    add     $8, %rbx                /* flat pointer += 8 */
    dec     %rcx
    jnz     1b

2:  pop     %rbx
    ret

.size ni_flattening, .-ni_flattening
