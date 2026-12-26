/* call-id: 816176 */
.text
.globl spark_shockdetect
.type spark_shockdetect,@function

spark_shockdetect:
    /* rdi = n, rsi = q, xmm0 = tiny, rdx = shock */
    testq %rdi, %rdi
    jle .Ldone

    pushq %r12
    pushq %r13

    movsd %xmm0, %xmm8          /* tiny kept in xmm8 */

    xorq %rcx, %rcx              /* i = 0 */

.Lloop:
    movq %rcx, %r9                /* i -> left cellnum+1 index base = i */
    leaq 1(%rcx), %r10             /* i+1 -> mid index base */
    leaq 2(%rcx), %r11             /* i+2 -> right index base */

    imulq $7, %r9, %r9
    imulq $7, %r10, %r10
    imulq $7, %r11, %r11

    leaq (%rsi,%r9,8), %r9         /* pointer to left cell (i-1) */
    leaq (%rsi,%r10,8), %r10       /* pointer to mid cell (i) */
    leaq (%rsi,%r11,8), %r11       /* pointer to right cell (i+1) */

    /* load densities */
    movsd (%r9), %xmm1             /* rho_left */
    movsd (%r10), %xmm2            /* rho_mid */
    movsd (%r11), %xmm3            /* rho_right */

    /* load pressures (offset 4*8=32) */
    movsd 32(%r9), %xmm4           /* p_left */
    movsd 32(%r10), %xmm5          /* p_mid */
    movsd 32(%r11), %xmm6          /* p_right */

    /* load gamma (offset 5*8=40) */
    movsd 40(%r9), %xmm7           /* gamma_left */
    movsd 40(%r10), %xmm9          /* gamma_mid */
    movsd 40(%r11), %xmm10         /* gamma_right */

    /* load x-velocity (offset 1*8=8) for left and right */
    movsd 8(%r9), %xmm11           /* u_left */
    movsd 8(%r11), %xmm12          /* u_right */

    /* --- pressure condition ---
       dp = 0.5 * |p_right - p_left|
       pmin = min(p_left, p_mid, p_right)
       cond1: dp >= 0.5 * pmin
    */
    movapd %xmm6, %xmm13
    subsd %xmm4, %xmm13             /* p_right - p_left */
    movapd .Labsmask(%rip), %xmm15
    andpd %xmm15, %xmm13
    mulsd .Lhalf(%rip), %xmm13      /* dp = 0.5*|diff| */

    movsd %xmm4, %xmm14
    minsd %xmm5, %xmm14
    minsd %xmm6, %xmm14
    mulsd .Lhalf(%rip), %xmm14      /* 0.5*pmin */

    xorq %r12, %r12
    ucomisd %xmm14, %xmm13
    jb .Lcond1_false
    movq $1, %r12
.Lcond1_false:

    /* --- velocity condition ---
       du = 0.5*(u_right - u_left)
       cs_x = sqrt(gamma_x * p_x / rho_x_eff)
       csmin = min of the three
       cond2: du <= -0.1 * csmin
    */
    movsd %xmm12, %xmm13
    subsd %xmm11, %xmm13            /* u_right - u_left */
    mulsd .Lhalf(%rip), %xmm13      /* du */

    /* rho_left effective */
    movsd %xmm1, %xmm14
    ucomisd %xmm8, %xmm14
    jae .Lrho_left_ok
    movsd %xmm8, %xmm14
.Lrho_left_ok:
    movsd %xmm7, %xmm15             /* gamma_left */
    mulsd %xmm4, %xmm15             /* gamma_left * p_left */
    divsd %xmm14, %xmm15
    sqrtsd %xmm15, %xmm15           /* cs_left */

    /* rho_mid effective */
    movsd %xmm2, %xmm14
    ucomisd %xmm8, %xmm14
    jae .Lrho_mid_ok
    movsd %xmm8, %xmm14
.Lrho_mid_ok:
    movsd %xmm9, %xmm0
    mulsd %xmm5, %xmm0
    divsd %xmm14, %xmm0
    sqrtsd %xmm0, %xmm0             /* cs_mid */

    minsd %xmm0, %xmm15             /* min(cs_left,cs_mid) */

    /* rho_right effective */
    movsd %xmm3, %xmm14
    ucomisd %xmm8, %xmm14
    jae .Lrho_right_ok
    movsd %xmm8, %xmm14
.Lrho_right_ok:
    movsd %xmm10, %xmm0
    mulsd %xmm6, %xmm0
    divsd %xmm14, %xmm0
    sqrtsd %xmm0, %xmm0             /* cs_right */

    minsd %xmm0, %xmm15             /* csmin */

    mulsd .Lnegtenth(%rip), %xmm15  /* -0.1 * csmin */

    xorq %r13, %r13
    ucomisd %xmm15, %xmm13
    ja .Lcond2_false
    movq $1, %r13
.Lcond2_false:

    andq %r13, %r12
    movq %r12, (%rdx,%rcx,8)

    incq %rcx
    cmpq %rdi, %rcx
    jl .Lloop

    popq %r13
    popq %r12

.Ldone:
    ret

.section .rodata
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.align 8
.Lhalf:
    .double 0.5
.align 8
.Lnegtenth:
    .double -0.1
