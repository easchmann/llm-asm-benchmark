/* call-id: 411560 */
.text
.globl spark_riemann
.type spark_riemann,@function

/*
void spark_riemann(long n, const double *qm, const double *qp, const long *shock,
                    long hybrid, double tiny, double *flux)

SysV args:
  rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux
*/

spark_riemann:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $560, %rsp

/*
Stack layout (byte offsets from rsp), all 8 bytes:
  0   tiny
  8   n
  16  qm
  24  qp
  32  shock
  40  hybrid
  48  flux
  56  f
  64  half(0.5)

  80  rho_L   88  u_L   96  v_L   104 w_L   112 p_L   120 gamma_L  128 re_L
  136 rho_R  144  u_R  152  v_R  160  w_R  168  p_R  176 gamma_R  184 re_R

  192 c_L
  200 c_R
  208 SL
  216 SR
  224 E_L
  232 E_R

  240 FL0 248 FL1 256 FL2 264 FL3 272 FL4
  280 FR0 288 FR1 296 FR2 304 FR3 312 FR4
  320 UL0 328 UL1 336 UL2 344 UL3 352 UL4
  360 UR0 368 UR1 376 UR2 384 UR3 392 UR4

  400 qs
  408 ps
  416 Sside
  424 d
  432 Us0 440 Us1 448 Us2 456 Us3 464 Us4
  472 Kbase (state base offset, as integer)
  480 Fbase
  488 Ubase
*/

    movsd %xmm0, 0(%rsp)
    movq %rdi, 8(%rsp)
    movq %rsi, 16(%rsp)
    movq %rdx, 24(%rsp)
    movq %rcx, 32(%rsp)
    movq %r8, 40(%rsp)
    movq %r9, 48(%rsp)
    movq $0, 56(%rsp)
    movq $0x3FE0000000000000, %rax
    movq %rax, 64(%rsp)

.face_loop:
    movq 8(%rsp), %rax
    movq 56(%rsp), %r15
    cmpq %rax, %r15
    jg .done

    movq 24(%rsp), %r12
    movq %r15, %rax
    imulq $56, %rax
    addq %rax, %r12
    movq 16(%rsp), %r13
    movq %r15, %rax
    incq %rax
    imulq $56, %rax
    addq %rax, %r13
    movq 48(%rsp), %rbx
    movq %r15, %rax
    imulq $40, %rax
    addq %rax, %rbx

    movsd 0(%r12), %xmm0
    movsd %xmm0, 80(%rsp)
    movsd 8(%r12), %xmm0
    movsd %xmm0, 88(%rsp)
    movsd 16(%r12), %xmm0
    movsd %xmm0, 96(%rsp)
    movsd 24(%r12), %xmm0
    movsd %xmm0, 104(%rsp)
    movsd 32(%r12), %xmm0
    movsd %xmm0, 112(%rsp)
    movsd 40(%r12), %xmm0
    movsd %xmm0, 120(%rsp)
    movsd 48(%r12), %xmm0
    movsd %xmm0, 128(%rsp)

    movsd 0(%r13), %xmm0
    movsd %xmm0, 136(%rsp)
    movsd 8(%r13), %xmm0
    movsd %xmm0, 144(%rsp)
    movsd 16(%r13), %xmm0
    movsd %xmm0, 152(%rsp)
    movsd 24(%r13), %xmm0
    movsd %xmm0, 160(%rsp)
    movsd 32(%r13), %xmm0
    movsd %xmm0, 168(%rsp)
    movsd 40(%r13), %xmm0
    movsd %xmm0, 176(%rsp)
    movsd 48(%r13), %xmm0
    movsd %xmm0, 184(%rsp)

    movsd 0(%rsp), %xmm15
    pxor %xmm14, %xmm14
    xorq %r14, %r14

    movsd 80(%rsp), %xmm0
    ucomisd %xmm14, %xmm0
    jbe .zc1
    ucomisd %xmm15, %xmm0
    jae .zc1
    movq $1, %r14
.zc1:
    movsd 136(%rsp), %xmm0
    ucomisd %xmm14, %xmm0
    jbe .zc2
    ucomisd %xmm15, %xmm0
    jae .zc2
    orq $1, %r14
.zc2:
    movsd 112(%rsp), %xmm0
    ucomisd %xmm14, %xmm0
    jbe .zc3
    ucomisd %xmm15, %xmm0
    jae .zc3
    orq $1, %r14
.zc3:
    movsd 168(%rsp), %xmm0
    ucomisd %xmm14, %xmm0
    jbe .zc4
    ucomisd %xmm15, %xmm0
    jae .zc4
    orq $1, %r14
.zc4:

    testq %r14, %r14
    jz .not_bad
    pxor %xmm0, %xmm0
    movsd %xmm0, 0(%rbx)
    movsd %xmm0, 8(%rbx)
    movsd %xmm0, 16(%rbx)
    movsd %xmm0, 24(%rbx)
    movsd %xmm0, 32(%rbx)
    jmp .next_face

.not_bad:
    movsd 120(%rsp), %xmm0
    mulsd 112(%rsp), %xmm0
    divsd 80(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 192(%rsp)

    movsd 176(%rsp), %xmm0
    mulsd 168(%rsp), %xmm0
    divsd 136(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 200(%rsp)

    movsd 88(%rsp), %xmm0
    subsd 192(%rsp), %xmm0
    movsd 144(%rsp), %xmm1
    subsd 200(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 208(%rsp)

    movsd 88(%rsp), %xmm0
    addsd 192(%rsp), %xmm0
    movsd 144(%rsp), %xmm1
    addsd 200(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 216(%rsp)

    movsd 88(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 96(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 104(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 80(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    addsd 128(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)

    movsd 144(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 152(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 160(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 136(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    addsd 184(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)

    movsd 80(%rsp), %xmm0
    movsd %xmm0, 320(%rsp)
    movsd 80(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    movsd %xmm0, 328(%rsp)
    movsd 80(%rsp), %xmm0
    mulsd 96(%rsp), %xmm0
    movsd %xmm0, 336(%rsp)
    movsd 80(%rsp), %xmm0
    mulsd 104(%rsp), %xmm0
    movsd %xmm0, 344(%rsp)
    movsd 224(%rsp), %xmm0
    movsd %xmm0, 352(%rsp)

    movsd 136(%rsp), %xmm0
    movsd %xmm0, 360(%rsp)
    movsd 136(%rsp), %xmm0
    mulsd 144(%rsp), %xmm0
    movsd %xmm0, 368(%rsp)
    movsd 136(%rsp), %xmm0
    mulsd 152(%rsp), %xmm0
    movsd %xmm0, 376(%rsp)
    movsd 136(%rsp), %xmm0
    mulsd 160(%rsp), %xmm0
    movsd %xmm0, 384(%rsp)
    movsd 232(%rsp), %xmm0
    movsd %xmm0, 392(%rsp)

    movsd 328(%rsp), %xmm0
    movsd %xmm0, 240(%rsp)
    movsd %xmm0, %xmm1
    mulsd 88(%rsp), %xmm1
    addsd 112(%rsp), %xmm1
    movsd %xmm1, 248(%rsp)
    movsd 328(%rsp), %xmm1
    mulsd 96(%rsp), %xmm1
    movsd %xmm1, 256(%rsp)
    movsd 328(%rsp), %xmm1
    mulsd 104(%rsp), %xmm1
    movsd %xmm1, 264(%rsp)
    movsd 224(%rsp), %xmm1
    addsd 112(%rsp), %xmm1
    mulsd 88(%rsp), %xmm1
    movsd %xmm1, 272(%rsp)

    movsd 368(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)
    movsd %xmm0, %xmm1
    mulsd 144(%rsp), %xmm1
    addsd 168(%rsp), %xmm1
    movsd %xmm1, 288(%rsp)
    movsd 368(%rsp), %xmm1
    mulsd 152(%rsp), %xmm1
    movsd %xmm1, 296(%rsp)
    movsd 368(%rsp), %xmm1
    mulsd 160(%rsp), %xmm1
    movsd %xmm1, 304(%rsp)
    movsd 232(%rsp), %xmm1
    addsd 168(%rsp), %xmm1
    mulsd 144(%rsp), %xmm1
    movsd %xmm1, 312(%rsp)

    movq 40(%rsp), %rax
    testq %rax, %rax
    jz .use_hllc

    movq 32(%rsp), %rax
    movq %r15, %rcx
    movq (%rax,%rcx,8), %rdx
    movq %r15, %rcx
    incq %rcx
    movq (%rax,%rcx,8), %rcx
    orq %rdx, %rcx
    jz .use_hllc

    /* ===== HLLE ===== */
    pxor %xmm14, %xmm14
    movsd 208(%rsp), %xmm0
    ucomisd %xmm14, %xmm0
    jbe .hlle_not_pos
    movq $0, %r11
.hlle_copyL:
    leaq 240(%rsp,%r11,8), %rax
    movsd (%rax), %xmm0
    movsd %xmm0, (%rbx,%r11,8)
    incq %r11
    cmpq $5, %r11
    jl .hlle_copyL
    jmp .next_face

.hlle_not_pos:
    movsd 216(%rsp), %xmm0
    ucomisd %xmm14, %xmm0
    jae .hlle_mid
    movq $0, %r11
.hlle_copyR:
    leaq 280(%rsp,%r11,8), %rax
    movsd (%rax), %xmm0
    movsd %xmm0, (%rbx,%r11,8)
    incq %r11
    cmpq $5, %r11
    jl .hlle_copyR
    jmp .next_face

.hlle_mid:
    movsd 216(%rsp), %xmm13
    movsd 208(%rsp), %xmm12
    movsd %xmm13, %xmm11
    subsd %xmm12, %xmm11
    movsd %xmm13, %xmm10
    mulsd %xmm12, %xmm10

    movq $0, %r11
.hlle_comp_loop:
    leaq 240(%rsp,%r11,8), %rax
    movsd (%rax), %xmm0
    leaq 280(%rsp,%r11,8), %rax
    movsd (%rax), %xmm1
    leaq 320(%rsp,%r11,8), %rax
    movsd (%rax), %xmm2
    leaq 360(%rsp,%r11,8), %rax
    movsd (%rax), %xmm3

    movsd %xmm13, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm12, %xmm5
    mulsd %xmm1, %xmm5
    subsd %xmm5, %xmm4

    movsd %xmm3, %xmm5
    subsd %xmm2, %xmm5
    mulsd %xmm10, %xmm5
    addsd %xmm5, %xmm4
    divsd %xmm11, %xmm4
    movsd %xmm4, (%rbx,%r11,8)

    incq %r11
    cmpq $5, %r11
    jl .hlle_comp_loop
    jmp .next_face

.use_hllc:
    pxor %xmm14, %xmm14
    movsd 208(%rsp), %xmm0
    ucomisd %xmm14, %xmm0
    jb .hllc_sl_neg
    movq $0, %r11
.hllc_copyL0:
    leaq 240(%rsp,%r11,8), %rax
    movsd (%rax), %xmm0
    movsd %xmm0, (%rbx,%r11,8)
    incq %r11
    cmpq $5, %r11
    jl .hllc_copyL0
    jmp .next_face

.hllc_sl_neg:
    /* numerR = rho_R*u_R*(SR-u_R) ; denomR = rho_R*(SR-u_R) */
    movsd 216(%rsp), %xmm0
    subsd 144(%rsp), %xmm0            /* SR - u_R */
    movsd 136(%rsp), %xmm6
    mulsd %xmm0, %xmm6                 /* denomR = rho_R*(SR-u_R) */
    movsd %xmm6, %xmm1
    mulsd 144(%rsp), %xmm1             /* numerR = rho_R*u_R*(SR-u_R) */

    /* numerL = rho_L*u_L*(SL-u_L) ; denomL = rho_L*(SL-u_L) */
    movsd 208(%rsp), %xmm2
    subsd 88(%rsp), %xmm2               /* SL - u_L */
    movsd 80(%rsp), %xmm7
    mulsd %xmm2, %xmm7                   /* denomL = rho_L*(SL-u_L) */
    movsd %xmm7, %xmm3
    mulsd 88(%rsp), %xmm3                 /* numerL = rho_L*u_L*(SL-u_L) */

    /* qs numerator = numerR - numerL + p_L - p_R */
    movsd %xmm1, %xmm0
    subsd %xmm3, %xmm0                     /* numerR - numerL */
    addsd 112(%rsp), %xmm0                 /* + p_L */
    subsd 168(%rsp), %xmm0                 /* - p_R */

    /* qs denominator = denomR - denomL */
    movsd %xmm6, %xmm1
    subsd %xmm7, %xmm1                      /* denomR - denomL */
    divsd %xmm1, %xmm0                       /* qs */
    movsd %xmm0, 400(%rsp)

    /* ps = denomL*(qs-u_L) + p_L   (denomL in xmm7) */
    movsd 400(%rsp), %xmm0
    subsd 88(%rsp), %xmm0
    mulsd %xmm7, %xmm0
    addsd 112(%rsp), %xmm0
    movsd %xmm0, 408(%rsp)

    pxor %xmm14, %xmm14
    movsd 400(%rsp), %xmm0
    ucomisd %xmm14, %xmm0
    jae .hllc_pick_L

    movsd 216(%rsp), %xmm0
    ucomisd %xmm14, %xmm0
    jae .hllc_pick_R

    movq $0, %r11
.hllc_copyR0:
    leaq 280(%rsp,%r11,8), %rax
    movsd (%rax), %xmm0
    movsd %xmm0, (%rbx,%r11,8)
    incq %r11
    cmpq $5, %r11
    jl .hllc_copyR0
    jmp .next_face

.hllc_pick_L:
    movsd 208(%rsp), %xmm0
    movsd %xmm0, 416(%rsp)
    movq $80, %rax
    movq %rax, 472(%rsp)
    movq $240, %rax
    movq %rax, 480(%rsp)
    movq $320, %rax
    movq %rax, 488(%rsp)
    jmp .hllc_common

.hllc_pick_R:
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 416(%rsp)
    movq $136, %rax
    movq %rax, 472(%rsp)
    movq $280, %rax
    movq %rax, 480(%rsp)
    movq $360, %rax
    movq %rax, 488(%rsp)
    jmp .hllc_common

.hllc_common:
    /* 472 = base offset of state (rho,u,v,w,p,gamma,re)
       480 = base offset of F_K
       488 = base offset of U_K
       S stored at 416(%rsp)
    */
    movsd 416(%rsp), %xmm0
    subsd 400(%rsp), %xmm0           /* d = S - qs */
    movsd %xmm0, 424(%rsp)

    movq 472(%rsp), %r8
    movq 480(%rsp), %r9
    movq 488(%rsp), %r10

    movsd 416(%rsp), %xmm1
    movsd (%rsp,%r8), %xmm2         /* u_K */
    subsd %xmm2, %xmm1                /* S - u_K */

    movsd 8(%rsp,%r8), %xmm3          /* rho_K is at offset+0, but we need rho first: fix below */
    /* actually rho_K is at offset r8+0, u_K at r8+8 */
    movsd (%rsp,%r8), %xmm3
    /* xmm3 currently = u_K (duplicate); reload rho_K properly */
    movq %r8, %rax
    movsd (%rsp,%rax), %xmm3          /* placeholder overwritten below */

    /* Correct loads: rho_K at [r8+0], u_K at [r8+8], v_K [r8+16], w_K [r8+24], p_K [r8+32] */
    movsd (%rsp,%r8), %xmm3           /* rho_K */
    movsd %xmm1, %xmm4
    mulsd %xmm3, %xmm4                 /* rho_K*(S-u_K) */
    divsd 424(%rsp), %xmm4              /* Us0 */
    movsd %xmm4, 432(%rsp)

    movsd %xmm4, %xmm5
    mulsd 400(%rsp), %xmm5               /* Us0*qs = Us1 */
    movsd %xmm5, 440(%rsp)

    movsd 16(%rsp,%r8), %xmm5              /* v_K */
    mulsd %xmm4, %xmm5                     /* Us0*v_K = Us2 */
    movsd %xmm5, 448(%rsp)

    movsd 24(%rsp,%r8), %xmm5               /* w_K */
    mulsd %xmm4, %xmm5                      /* Us0*w_K = Us3 */
    movsd %xmm5, 456(%rsp)

    /* Us4 = E_K*(S-u_K)/d + (ps*qs - p_K*u_K)/d */
    movsd 32(%rsp,%r10), %xmm5                /* E_K (5th element of U_K array, offset+32) */
    mulsd %xmm1, %xmm5                       /* E_K*(S-u_K) */
    divsd 424(%rsp), %xmm5                    /* term1 */

    movsd 408(%rsp), %xmm6
    mulsd 400(%rsp), %xmm6                    /* ps*qs */
    movsd 32(%rsp,%r8), %xmm7                    /* p_K */
    movsd (%rsp,%r8), %xmm2                     /* u_K (reload) */
    mulsd %xmm2, %xmm7                             /* p_K*u_K */
    subsd %xmm7, %xmm6                              /* ps*qs - p_K*u_K */
    divsd 424(%rsp), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 464(%rsp)

    /* F = F_K + S*(Us - U_K), 5 components */
    movq $0, %r11
.hllc_final_loop:
    movsd (%rsp,%r9), %xmm0       /* F_K[i] */
    movsd 432(%rsp,%r11,8), %xmm1        /* Us[i] */
    movsd (%rsp,%r10), %xmm2         /* U_K[i] */
    subsd %xmm2, %xmm1                  /* Us-U_K */
    mulsd 416(%rsp), %xmm1                /* S*(Us-U_K) */
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rbx,%r11,8)

    addq $8, %r9
    addq $8, %r10
    incq %r11
    cmpq $5, %r11
    jl .hllc_final_loop

    jmp .next_face

.next_face:
    movq 56(%rsp), %rax
    incq %rax
    movq %rax, 56(%rsp)
    jmp .face_loop

.done:
    add $560, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size spark_riemann, .-spark_riemann
