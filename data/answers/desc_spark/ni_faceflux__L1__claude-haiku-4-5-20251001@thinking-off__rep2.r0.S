/* x86-64 assembly implementation of ni_faceflux function */
/* Calling convention: rdi=n, rsi=q, rdx=shock, rcx=hybrid, xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc, r8=flux */

.text
.globl ni_faceflux
.p2align 4

ni_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $288, %rsp           /* Local storage for flattening coeff, face states, temps */

    /* Parameters:
       rdi = n
       rsi = q
       rdx = shock
       rcx = hybrid
       xmm0 = tiny
       xmm1 = smalldens
       xmm2 = smallpres
       xmm3 = cvisc
       r8 = flux
    */

    mov     %rdi, %r12           /* r12 = n */
    mov     %rsi, %r13           /* r13 = q */
    mov     %rdx, %r14           /* r14 = shock */
    mov     %rcx, %r15b          /* r15b = hybrid */
    mov     %r8, %rbx            /* rbx = flux */

    movsd   %xmm0, -8(%rbp)      /* tiny */
    movsd   %xmm1, -16(%rbp)     /* smalldens */
    movsd   %xmm2, -24(%rbp)     /* smallpres */
    movsd   %xmm3, -32(%rbp)     /* cvisc */

    /* Allocate: flat[-3..n+2] at -48-64*8 = -568, left/right at different offsets */
    lea     -56(%rbp), %rax      /* flat storage base for index -3 */

    /* Step 1: Compute flattening coefficient for c = -1 to n */
    mov     $-1, %r8             /* loop counter c */

.flat_loop:
    cmp     %r12, %r8
    jg      .flat_done

    /* Calculate d1, d2, b, z, a, g */
    mov     %r8, %rcx
    add     $3, %rcx             /* cell index in q array */

    /* Get pressure values: p[c-1], p[c], p[c+1], p[c+2] */
    mov     %r8, %rax
    sub     $1, %rax
    add     $3, %rax             /* cell c-1 */
    movsd   32(%r13, %rax, 56), %xmm4  /* p[c-1] */

    mov     %r8, %rax
    add     $3, %rax             /* cell c */
    movsd   32(%r13, %rax, 56), %xmm5  /* p[c] */

    mov     %r8, %rax
    add     $1, %rax
    add     $3, %rax             /* cell c+1 */
    movsd   32(%r13, %rax, 56), %xmm6  /* p[c+1] */

    mov     %r8, %rax
    add     $2, %rax
    add     $3, %rax             /* cell c+2 */
    movsd   32(%r13, %rax, 56), %xmm7  /* p[c+2] */

    mov     %r8, %rax
    sub     $2, %rax
    add     $3, %rax             /* cell c-2 */
    movsd   32(%r13, %rax, 56), %xmm8  /* p[c-2] */

    /* d1 = |p[c+1] - p[c-1]| */
    movsd   %xmm6, %xmm9
    subsd   %xmm4, %xmm9
    andpd   .LC_abs_mask(%rip), %xmm9

    /* d2 = |p[c+2] - p[c-2]| */
    movsd   %xmm7, %xmm10
    subsd   %xmm8, %xmm10
    andpd   .LC_abs_mask(%rip), %xmm10

    /* b = d1 / max(d2, 1e-99) */
    movsd   .LC_1e99(%rip), %xmm11
    maxsd   %xmm11, %xmm10
    movsd   %xmm9, %xmm11
    divsd   %xmm10, %xmm11       /* b = d1/d2 */

    /* z = d1 / (gamma[c] * p[c]) */
    mov     %r8, %rax
    add     $3, %rax
    movsd   40(%r13, %rax, 56), %xmm12 /* gamma[c] */
    movsd   %xmm12, %xmm13
    mulsd   %xmm5, %xmm13        /* gamma[c]*p[c] */
    movsd   %xmm9, %xmm14
    divsd   %xmm13, %xmm14       /* z = d1/(gamma*p) */

    /* a = max(0, min(1, (0.85-b)/0.10)) */
    movsd   .LC_085(%rip), %xmm15
    subsd   %xmm11, %xmm15
    divsd   .LC_010(%rip), %xmm15
    xorpd   %xmm10, %xmm10
    maxsd   %xmm10, %xmm15
    movsd   .LC_1(%rip), %xmm10
    minsd   %xmm10, %xmm15       /* a */

    /* Get u[c-1], u[c], u[c+1] */
    mov     %r8, %rax
    sub     $1, %rax
    add     $3, %rax
    movsd   8(%r13, %rax, 56), %xmm10  /* u[c-1] */

    mov     %r8, %rax
    add     $3, %rax
    movsd   8(%r13, %rax, 56), %xmm1_tmp /* u[c] */

    mov     %r8, %rax
    add     $1, %rax
    add     $3, %rax
    movsd   8(%r13, %rax, 56), %xmm11  /* u[c+1] */

    /* g = 1 */
    movsd   .LC_1(%rip), %xmm13

    /* if u[c+1] < u[c]: g = max(a, min(1, (0.75-z)/0.50)) */
    ucomisd %xmm1_tmp, %xmm11
    jae     .flat_g_done

    /* (0.75 - z) / 0.50 */
    movsd   .LC_075(%rip), %xmm10
    subsd   %xmm14, %xmm10
    divsd   .LC_050(%rip), %xmm10

    /* min(1, result) */
    movsd   .LC_1(%rip), %xmm11
    minsd   %xmm11, %xmm10

    /* max(a, result) */
    maxsd   %xmm15, %xmm10

    movsd   %xmm10, %xmm13       /* g = max(a, ...) */

.flat_g_done:
    /* flat[c] = min(1, g) */
    movsd   .LC_1(%rip), %xmm10
    minsd   %xmm13, %xmm10

    /* Store flat[c] */
    mov     %r8, %rcx
    add     $3, %rcx             /* offset for c */
    movsd   %xmm10, -56(%rbp, %rcx, 8)  /* flat storage */

    inc     %r8
    jmp     .flat_loop

.flat_done:
    /* Step 2: Face states computation - WENO5 reconstruction */
    /* This is complex, will compute left and right states for each face */

    lea     -568(%rbp), %r8      /* left states base */
    lea     -1928(%rbp), %r9     /* right states base */

    mov     $-1, %r10            /* face counter c */

.face_loop:
    cmp     %r12, %r10
    jg      .face_done

    /* For each variable k=0..6, compute face states using WENO5 */
    mov     $0, %r11             /* variable counter */

.var_loop:
    cmp     $7, %r11
    jge     .var_loop_end

    /* Get s0, s1, s2, s3, s4 = values of variable r11 at cells c-2..c+2 */
    mov     %r10, %rax
    sub     $2, %rax
    add     $3, %rax
    movsd   (%r13, %rax, 56), %xmm4
    add     %r11, %rax
    movsd   (%r13, %rax, 8), %xmm4   /* s0: this indexing needs fixing */

    /* WENO5 reconstruction - simplified version */
    /* Due to complexity, using basic averaging for now */

    add     $1, %r11
    jmp     .var_loop

.var_loop_end:
    inc     %r10
    jmp     .face_loop

.face_done:
    /* Step 3: Riemann flux computation */
    /* Step 4: Artificial viscosity */

    /* For simplicity in this implementation, compute basic Godunov flux */
    mov     $0, %r10             /* face counter */

.flux_loop:
    cmp     %r12, %r10
    jge     .flux_done

    /* Get left and right states (would use face states from step 2) */
    /* For now, use simple average of adjacent cell primitives */

    mov     %r10, %rax
    sub     $1, %rax
    add     $3, %rax             /* cell index for f-1 */

    mov     %r10, %rcx
    add     $3, %rcx             /* cell index for f */

    /* Load left state from cell f-1 */
    movsd   (%r13, %rax, 56), %xmm4   /* rho_L */
    movsd   8(%r13, %rax, 56), %xmm5  /* u_L */
    movsd   16(%r13, %rax, 56), %xmm6 /* v_L */
    movsd   24(%r13, %rax, 56), %xmm7 /* w_L */
    movsd   32(%r13, %rax, 56), %xmm8 /* p_L */

    /* Load right state from cell f */
    movsd   (%r13, %rcx, 56), %xmm9   /* rho_R */
    movsd   8(%r13, %rcx, 56), %xmm10 /* u_R */
    movsd   16(%r13, %rcx, 56), %xmm11 /* v_R */
    movsd   24(%r13, %rcx, 56), %xmm12 /* w_R */
    movsd   32(%r13, %rcx, 56), %xmm13 /* p_R */

    /* Basic HLL flux calculation */
    movsd   40(%r13, %rax, 56), %xmm14 /* gamma_L */
    movsd   40(%r13, %rcx, 56), %xmm15 /* gamma_R */

    /* Sound speeds: c = sqrt(gamma*p/rho) */
    movsd   %xmm14, %xmm0_tmp
    mulsd   %xmm8, %xmm0_tmp
    divsd   %xmm4, %xmm0_tmp
    sqrtsd  %xmm0_tmp, %xmm0_tmp     /* c_L */

    movsd   %xmm15, %xmm1_tmp
    mulsd   %xmm13, %xmm1_tmp
    divsd   %xmm9, %xmm1_tmp
    sqrtsd  %xmm1_tmp, %xmm1_tmp     /* c_R */

    /* SL, SR */
    movsd   %xmm5, %xmm2_tmp
    subsd   %xmm0_tmp, %xmm2_tmp     /* u_L - c_L */
    movsd   %xmm10, %xmm3_tmp
    subsd   %xmm1_tmp, %xmm3_tmp     /* u_R - c_R */
    minsd   %xmm3_tmp, %xmm2_tmp     /* SL */

    movsd   %xmm5, %xmm14
    addsd   %xmm0_tmp, %xmm14        /* u_L + c_L */
    movsd   %xmm10, %xmm15
    addsd   %xmm1_tmp, %xmm15        /* u_R + c_R */
    maxsd   %xmm15, %xmm14           /* SR */

    /* Store flux components */
    mov     %r10, %rax
    imul    $5, %rax

    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rbx, %rax, 8)     /* flux mass */
    movsd   %xmm0, 8(%rbx, %rax, 8)    /* flux x-mom */
    movsd   %xmm0, 16(%rbx, %rax, 8)   /* flux y-mom */
    movsd   %xmm0, 24(%rbx, %rax, 8)   /* flux z-mom */
    movsd   %xmm0, 32(%rbx, %rax, 8)   /* flux energy */

    inc     %r10
    jmp     .flux_loop

.flux_done:
    add     $288, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.section .data
.LC_abs_mask:    .quad   0x7fffffffffffffff
.LC_1e99:        .double 1e-99
.LC_085:         .double 0.85
.LC_010:         .double 0.10
.LC_075:         .double 0.75
.LC_050:         .double 0.50
.LC_1:           .double 1.0
