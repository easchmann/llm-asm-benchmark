/* spark_faceflux: x86-64 SysV, AT&T syntax */
.text
.globl spark_faceflux
.type spark_faceflux,@function

/* Saved-args frame (relative to our frame pointer rbp2, see below) */
#define ARG_N      0
#define ARG_Q      8
#define ARG_SHOCK  16
#define ARG_HYBRID 24
#define ARG_TINY   32
#define ARG_SMALLD 40
#define ARG_SMALLP 48
#define ARG_CVISC  56
#define ARG_FLUX   64
#define ARGS_SIZE  80

/* We keep a dedicated callee-saved register r14 pointing at this fixed
   args frame for the whole function, so offsets never shift due to
   nested sub/add of rsp elsewhere. */

spark_faceflux:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $ARGS_SIZE, %rsp
    mov %rsp, %r14              /* r14 = fixed args frame pointer */

    mov %rdi, ARG_N(%r14)
    mov %rsi, ARG_Q(%r14)
    mov %rdx, ARG_SHOCK(%r14)
    mov %rcx, ARG_HYBRID(%r14)
    movsd %xmm0, ARG_TINY(%r14)
    movsd %xmm1, ARG_SMALLD(%r14)
    movsd %xmm2, ARG_SMALLP(%r14)
    movsd %xmm3, ARG_CVISC(%r14)
    mov %r8, ARG_FLUX(%r14)

    mov ARG_N(%r14), %r15        /* r15 = n, fixed for whole function */

    /* count = n+2 cells (c = -1..n) */
    mov %r15, %rax
    add $2, %rax
    mov %rax, %rbx               /* rbx = count, fixed */

    /* allocate: flat[count] + qr[count*7] + ql[count*7] doubles = count*15 doubles */
    mov %rbx, %rax
    imul $15, %rax
    imul $8, %rax
    add $15, %rax
    and $-16, %rax
    sub %rax, %rsp
    mov %rsp, %r13                /* r13 = flat base, fixed for whole function */

    /* qr base = r13 + count*8 ; ql base = qr base + count*56 */
    mov %rbx, %rax
    imul $8, %rax
    lea (%r13,%rax), %r12         /* r12 = qr base, fixed */
    mov %rbx, %rax
    imul $56, %rax
    lea (%r12,%rax), %rbp         /* rbp = ql base, fixed  (we no longer need rbp as frame ptr) */

    /* -------- Step 1: flattening -------- */
    mov $-1, %r10                 /* c */
.flat_loop:
    cmp %r15, %r10
    jg .flat_done

    movsd .LC1(%rip), %xmm8        /* running min */
    mov $-1, %r11                  /* k */
.flat_k_loop:
    cmp $1, %r11
    jg .flat_k_done

    mov %r10, %r9
    add %r11, %r9                   /* j = c+k */

    mov ARG_Q(%r14), %rdi
    lea 4(%r9), %rax
    imul $56, %rax
    add %rdi, %rax                  /* &q[j] */

    movsd 32(%rax), %xmm0           /* p_j */
    movsd 40(%rax), %xmm1           /* gamma_j */
    movsd 32+56(%rax), %xmm2        /* p_{j+1} */
    movsd 32-56(%rax), %xmm3        /* p_{j-1} */
    movsd 32+112(%rax), %xmm4       /* p_{j+2} */
    movsd 32-112(%rax), %xmm5       /* p_{j-2} */
    movsd 8+56(%rax), %xmm6         /* u_{j+1} */
    movsd 8-56(%rax), %xmm7         /* u_{j-1} */

    movsd %xmm2, %xmm9
    subsd %xmm3, %xmm9
    andpd .LCABS(%rip), %xmm9       /* d */

    movsd %xmm4, %xmm10
    subsd %xmm5, %xmm10
    andpd .LCABS(%rip), %xmm10
    movsd .LCEPS(%rip), %xmm11
    maxsd %xmm11, %xmm10            /* denom */

    movsd %xmm9, %xmm12
    divsd %xmm10, %xmm12             /* beta */

    movsd %xmm1, %xmm13
    mulsd %xmm0, %xmm13
    movsd %xmm9, %xmm14
    divsd %xmm13, %xmm14              /* z */

    comisd %xmm7, %xmm6
    jae .flat_val_one
    movsd .LC085(%rip), %xmm0
    subsd %xmm12, %xmm0
    mulsd .LCINV010(%rip), %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    movsd .LC1(%rip), %xmm1
    minsd %xmm1, %xmm0
    movsd .LC075(%rip), %xmm1
    subsd %xmm14, %xmm1
    mulsd .LCINV050(%rip), %xmm1
    movsd .LC1(%rip), %xmm2
    minsd %xmm2, %xmm1
    maxsd %xmm1, %xmm0
    jmp .flat_val_done
.flat_val_one:
    movsd .LC1(%rip), %xmm0
.flat_val_done:
    minsd %xmm0, %xmm8

    inc %r11
    jmp .flat_k_loop
.flat_k_done:
    mov %r10, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm8, (%r13,%rax)

    inc %r10
    jmp .flat_loop
.flat_done:

    /* -------- Step 2: reconstruction -------- */
    mov $-1, %r10                   /* c */
.recon_c_loop:
    cmp %r15, %r10
    jg .recon_c_done

    mov %r10, %rax
    add $1, %rax
    imul $8, %rax
    movsd (%r13,%rax), %xmm15        /* coeff (kept whole var loop) */

    xor %rcx, %rcx                    /* var */
.recon_v_loop:
    cmp $7, %rcx
    jge .recon_v_done

    mov ARG_Q(%r14), %rdi
    lea -2(%r10), %rax
    add $4, %rax
    imul $56, %rax
    add %rdi, %rax                     /* &q[c-2] cell base */
    mov %rcx, %rdx
    imul $8, %rdx
    movsd (%rax,%rdx), %xmm0            /* s0 */
    movsd 56(%rax,%rdx), %xmm1          /* s1 */
    movsd 112(%rax,%rdx), %xmm2         /* s2 */
    movsd 168(%rax,%rdx), %xmm3         /* s3 */
    movsd 224(%rax,%rdx), %xmm4         /* s4 */

    /* stash s0..s4 on a small local scratch area so we have free xmm regs */
    sub $96, %rsp
    movsd %xmm0, 0(%rsp)
    movsd %xmm1, 8(%rsp)
    movsd %xmm2, 16(%rsp)
    movsd %xmm3, 24(%rsp)
    movsd %xmm4, 32(%rsp)

    /* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
    movsd 0(%rsp), %xmm5
    movsd 8(%rsp), %xmm6
    mulsd .LC2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd 16(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    mulsd .LC1312(%rip), %xmm5

    movsd 0(%rsp), %xmm6
    movsd 8(%rsp), %xmm7
    mulsd .LC4(%rip), %xmm7
    subsd %xmm7, %xmm6
    movsd 16(%rsp), %xmm0
    mulsd .LC3(%rip), %xmm0
    addsd %xmm0, %xmm6
    mulsd %xmm6, %xmm6
    mulsd .LC025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 40(%rsp)                /* b1 */

    /* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd 8(%rsp), %xmm5
    movsd 16(%rsp), %xmm6
    mulsd .LC2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd 24(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    mulsd .LC1312(%rip), %xmm5
    movsd 8(%rsp), %xmm6
    subsd 24(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    mulsd .LC025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 48(%rsp)                 /* b2 */

    /* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
    movsd 16(%rsp), %xmm5
    movsd 24(%rsp), %xmm6
    mulsd .LC2(%rip), %xmm6
    subsd %xmm6, %xmm5
    addsd 32(%rsp), %xmm5
    mulsd %xmm5, %xmm5
    mulsd .LC1312(%rip), %xmm5
    movsd 16(%rsp), %xmm6
    mulsd .LC3(%rip), %xmm6
    movsd 24(%rsp), %xmm7
    mulsd .LC4(%rip), %xmm7
    subsd %xmm7, %xmm6
    addsd 32(%rsp), %xmm6
    mulsd %xmm6, %xmm6
    mulsd .LC025(%rip), %xmm6
    addsd %xmm6, %xmm5
    movsd %xmm5, 56(%rsp)                   /* b3 */

    /* tau = |b1-b3| */
    movsd 40(%rsp), %xmm12
    subsd 56(%rsp), %xmm12
    andpd .LCABS(%rip), %xmm12
    movsd %xmm12, 64(%rsp)                  /* tau */

    /* c1,c2,c3 */
    movsd 40(%rsp), %xmm5
    addsd .LCEPS36(%rip), %xmm5
    movsd 64(%rsp), %xmm13
    divsd %xmm5, %xmm13
    addsd .LC1(%rip), %xmm13
    movsd %xmm13, 40(%rsp)                   /* c1 (overwrite b1 slot) */

    movsd 48(%rsp), %xmm5
    addsd .LCEPS36(%rip), %xmm5
    movsd 64(%rsp), %xmm14
    divsd %xmm5, %xmm14
    addsd .LC1(%rip), %xmm14
    movsd %xmm14, 48(%rsp)                    /* c2 */

    movsd 56(%rsp), %xmm5
    addsd .LCEPS36(%rip), %xmm5
    movsd 64(%rsp), %xmm6
    divsd %xmm5, %xmm6
    addsd .LC1(%rip), %xmm6
    movsd %xmm6, 56(%rsp)                      /* c3 */

    /* weights right: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3, normalize */
    movsd 40(%rsp), %xmm13
    mulsd .LC01(%rip), %xmm13
    movsd 48(%rsp), %xmm14
    mulsd .LC06(%rip), %xmm14
    movsd 56(%rsp), %xmm6
    mulsd .LC03(%rip), %xmm6
    movsd %xmm13, %xmm7
    addsd %xmm14, %xmm7
    addsd %xmm6, %xmm7
    divsd %xmm7, %xmm13
    divsd %xmm7, %xmm14
    divsd %xmm7, %xmm6

    /* poly1 = (2s0-7s1+11s2)/6 */
    movsd 0(%rsp), %xmm0
    mulsd .LC2(%rip), %xmm0
    movsd 8(%rsp), %xmm1
    mulsd .LC7(%rip), %xmm1
    subsd %xmm1, %xmm0
    movsd 16(%rsp), %xmm1
    mulsd .LC11(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd .LCINV6(%rip), %xmm0
    mulsd %xmm13, %xmm0
    /* poly2 = (-s1+5s2+2s3)/6 */
    movsd 8(%rsp), %xmm1
    xorpd .LCNEG(%rip), %xmm1
    movsd 16(%rsp), %xmm2
    mulsd .LC5(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rsp), %xmm2
    mulsd .LC2(%rip), %xmm2
    addsd %xmm2, %xmm1
    mulsd .LCINV6(%rip), %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0
    /* poly3 = (2s2+5s3-s4)/6 */
    movsd 16(%rsp), %xmm1
    mulsd .LC2(%rip), %xmm1
    movsd 24(%rsp), %xmm2
    mulsd .LC5(%rip), %xmm2
    addsd %xmm2, %xmm1
    movsd 32(%rsp), %xmm2
    subsd %xmm2, %xmm1
    mulsd .LCINV6(%rip), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0                       /* xmm0 = right raw */

    /* mix with s2 */
    movsd 16(%rsp), %xmm2                     /* s2 */
    movsd %xmm0, %xmm1
    mulsd %xmm15, %xmm1
    movsd .LC1(%rip), %xmm5
    subsd %xmm15, %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm1
    movsd %xmm1, 72(%rsp)                      /* right_mixed */

    /* weights left: w1=0.3*c1, w2=0.6*c2, w3=0.1*c3 */
    movsd 40(%rsp), %xmm13
    mulsd .LC03(%rip), %xmm13
    movsd 48(%rsp), %xmm14
    mulsd .LC06(%rip), %xmm14
    movsd 56(%rsp), %xmm6
    mulsd .LC01(%rip), %xmm6
    movsd %xmm13, %xmm7
    addsd %xmm14, %xmm7
    addsd %xmm6, %xmm7
    divsd %xmm7, %xmm13
    divsd %xmm7, %xmm14
    divsd %xmm7, %xmm6

    /* lpoly1 = (-s0+5s1+2s2)/6 */
    movsd 0(%rsp), %xmm0
    xorpd .LCNEG(%rip), %xmm0
    movsd 8(%rsp), %xmm1
    mulsd .LC5(%rip), %xmm1
    addsd %xmm1, %xmm0
    movsd 16(%rsp), %xmm1
    mulsd .LC2(%rip), %xmm1
    addsd %xmm1, %xmm0
    mulsd .LCINV6(%rip), %xmm0
    mulsd %xmm13, %xmm0
    /* lpoly2 = (2s1+5s2-s3)/6 */
    movsd 8(%rsp), %xmm1
    mulsd .LC2(%rip), %xmm1
    movsd 16(%rsp), %xmm5
    mulsd .LC5(%rip), %xmm5
    addsd %xmm5, %xmm1
    movsd 24(%rsp), %xmm5
    subsd %xmm5, %xmm1
    mulsd .LCINV6(%rip), %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0
    /* lpoly3 = (11s2-7s3+2s4)/6 */
    movsd 16(%rsp), %xmm1
    mulsd .LC11(%rip), %xmm1
    movsd 24(%rsp), %xmm5
    mulsd .LC7(%rip), %xmm5
    subsd %xmm5, %xmm1
    movsd 32(%rsp), %xmm5
    mulsd .LC2(%rip), %xmm5
    addsd %xmm5, %xmm1
    mulsd .LCINV6(%rip), %xmm1
    mulsd %xmm6, %xmm1
    addsd %xmm1, %xmm0                        /* left raw */

    movsd 16(%rsp), %xmm2                      /* s2 */
    movsd %xmm0, %xmm1
    mulsd %xmm15, %xmm1
    movsd .LC1(%rip), %xmm5
    subsd %xmm15, %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm1
    movsd %xmm1, 80(%rsp)                       /* left_mixed */

    movsd 72(%rsp), %xmm0                       /* right_mixed */
    movsd 80(%rsp), %xmm1                       /* left_mixed */
    movsd 16(%rsp), %xmm2                       /* s2 */

    movsd %xmm0, %xmm5
    subsd %xmm2, %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm1, %xmm6
    mulsd %xmm6, %xmm5
    xorpd %xmm7, %xmm7
    comisd %xmm7, %xmm5
    jg .recon_keep
    movsd %xmm2, %xmm0
    movsd %xmm2, %xmm1
.recon_keep:

    /* clamps: var 0 = density, var 4 = pressure */
    cmp $0, %rcx
    jne .recon_notdens
    movsd ARG_SMALLD(%r14), %xmm5
    maxsd %xmm5, %xmm0
    maxsd %xmm5, %xmm1
    jmp .recon_store
.recon_notdens:
    cmp $4, %rcx
    jne .recon_store
    movsd ARG_SMALLP(%r14), %xmm5
    maxsd %xmm5, %xmm0
    maxsd %xmm5, %xmm1
.recon_store:
    add $96, %rsp

    /* store qr[c][var]=xmm0, ql[c][var]=xmm1 */
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax
    mov %rcx, %rdx
    imul $8, %rdx
    add %rdx, %rax
    movsd %xmm0, (%r12,%rax)
    movsd %xmm1, (%rbp,%rax)

    inc %rcx
    jmp .recon_v_loop
.recon_v_done:
    inc %r10
    jmp .recon_c_loop
.recon_c_done:

    /* -------- Step 3 & 4: loop over faces f = 0..n -------- */
    xor %r10, %r10
.face_loop:
    cmp %r15, %r10
    jg .face_done

    /* left state = qr[index f] (cell f-1 -> idx f) */
    mov %r10, %rax
    imul $56, %rax
    lea (%r12,%rax), %r8
    /* right state = ql[index f+1] (cell f -> idx f+1) */
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax
    lea (%rbp,%rax), %r9

    mov ARG_FLUX(%r14), %rdi
    mov %r10, %rax
    imul $40, %rax
    add %rax, %rdi                 /* &flux[5*f] */

    /* save left/right pointers and flux ptr; we will use a big local scratch area */
    sub $256, %rsp
    mov %r8, 0(%rsp)
    mov %r9, 8(%rsp)
    mov %rdi, 16(%rsp)

    movsd 0(%r8), %xmm0
    movsd 8(%r8), %xmm1
    movsd 16(%r8), %xmm2
    movsd 24(%r8), %xmm3
    movsd 32(%r8), %xmm4
    movsd 40(%r8), %xmm5
    movsd 48(%r8), %xmm6
    movsd %xmm0, 24(%rsp)   /* rhoL */
    movsd %xmm1, 32(%rsp)   /* uL */
    movsd %xmm2, 40(%rsp)   /* vL */
    movsd %xmm3, 48(%rsp)   /* wL */
    movsd %xmm4, 56(%rsp)   /* pL */
    movsd %xmm5, 64(%rsp)   /* gammaL */
    movsd %xmm6, 72(%rsp)   /* eintL */

    movsd 0(%r9), %xmm0
    movsd 8(%r9), %xmm1
    movsd 16(%r9), %xmm2
    movsd 24(%r9), %xmm3
    movsd 32(%r9), %xmm4
    movsd 40(%r9), %xmm5
    movsd 48(%r9), %xmm6
    movsd %xmm0, 80(%rsp)    /* rhoR */
    movsd %xmm1, 88(%rsp)    /* uR */
    movsd %xmm2, 96(%rsp)    /* vR */
    movsd %xmm3, 104(%rsp)   /* wR */
    movsd %xmm4, 112(%rsp)   /* pR */
    movsd %xmm5, 120(%rsp)   /* gammaR */
    movsd %xmm6, 128(%rsp)   /* eintR */

    /* tiny check */
    movsd ARG_TINY(%r14), %xmm14
    xorpd %xmm15, %xmm15
    xor %r11, %r11

    movsd 24(%rsp), %xmm0
    comisd %xmm15, %xmm0
    jbe .tchk1
    comisd %xmm14, %xmm0
    jae .tchk1
    mov $1, %r11
.tchk1:
    movsd 80(%rsp), %xmm0
    comisd %xmm15, %xmm0
    jbe .tchk2
    comisd %xmm14, %xmm0
    jae .tchk2
    mov $1, %r11
.tchk2:
    movsd 56(%rsp), %xmm0
    comisd %xmm15, %xmm0
    jbe .tchk3
    comisd %xmm14, %xmm0
    jae .tchk3
    mov $1, %r11
.tchk3:
    movsd 112(%rsp), %xmm0
    comisd %xmm15, %xmm0
    jbe .tchk4
    comisd %xmm14, %xmm0
    jae .tchk4
    mov $1, %r11
.tchk4:
    test %r11, %r11
    jnz .flux_zero

    /* sound speeds */
    movsd 64(%rsp), %xmm0
    mulsd 56(%rsp), %xmm0
    divsd 24(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 136(%rsp)    /* csL */

    movsd 120(%rsp), %xmm0
    mulsd 112(%rsp), %xmm0
    divsd 80(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 144(%rsp)    /* csR */

    /* EL */
    movsd 32(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 40(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 48(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 24(%rsp), %xmm0
    mulsd .LC05(%rip), %xmm0
    addsd 72(%rsp), %xmm0
    movsd %xmm0, 152(%rsp)     /* EL */

    /* ER */
    movsd 88(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 96(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 104(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 80(%rsp), %xmm0
    mulsd .LC05(%rip), %xmm0
    addsd 128(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)      /* ER */

    /* UL = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL) at 168..207 */
    movsd 24(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)
    movsd 24(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    movsd 24(%rsp), %xmm0
    mulsd 40(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)
    movsd 24(%rsp), %xmm0
    mulsd 48(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)

    /* need more scratch - grow region */
    sub $256, %rsp
    /* now previous [rsp_old+k] is [rsp+256+k] */

    /* UR at new 0..39 */
    movsd 256+80(%rsp), %xmm0
    movsd %xmm0, 0(%rsp)
    movsd 256+80(%rsp), %xmm0
    mulsd 256+88(%rsp), %xmm0
    movsd %xmm0, 8(%rsp)
    movsd 256+80(%rsp), %xmm0
    mulsd 256+96(%rsp), %xmm0
    movsd %xmm0, 16(%rsp)
    movsd 256+80(%rsp), %xmm0
    mulsd 256+104(%rsp), %xmm0
    movsd %xmm0, 24(%rsp)
    movsd 256+160(%rsp), %xmm0
    movsd %xmm0, 32(%rsp)

    /* FL at 40..79: (rhoL*uL, rhoL*uL*uL+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL) */
    movsd 256+24(%rsp), %xmm0
    mulsd 256+32(%rsp), %xmm0
    movsd %xmm0, 40(%rsp)
    movsd 256+24(%rsp), %xmm1
    mulsd 256+32(%rsp), %xmm1
    mulsd 256+32(%rsp), %xmm1
    addsd 256+56(%rsp), %xmm1
    movsd %xmm1, 48(%rsp)
    movsd 40(%rsp), %xmm2
    mulsd 256+40(%rsp), %xmm2
    movsd %xmm2, 56(%rsp)
    movsd 40(%rsp), %xmm3
    mulsd 256+48(%rsp), %xmm3
    movsd %xmm3, 64(%rsp)
    movsd 256+152(%rsp), %xmm4
    addsd 256+56(%rsp), %xmm4
    mulsd 256+32(%rsp), %xmm4
    movsd %xmm4, 72(%rsp)

    /* FR at 80..119 */
    movsd 256+80(%rsp), %xmm0
    mulsd 256+88(%rsp), %xmm0
    movsd %xmm0, 80(%rsp)
    movsd 256+80(%rsp), %xmm1
    mulsd 256+88(%rsp), %xmm1
    mulsd 256+88(%rsp), %xmm1
    addsd 256+112(%rsp), %xmm1
    movsd %xmm1, 88(%rsp)
    movsd 80(%rsp), %xmm2
    mulsd 256+96(%rsp), %xmm2
    movsd %xmm2, 96(%rsp)
    movsd 80(%rsp), %xmm3
    mulsd 256+104(%rsp), %xmm3
    movsd %xmm3, 104(%rsp)
    movsd 256+160(%rsp), %xmm4
    addsd 256+112(%rsp), %xmm4
    mulsd 256+88(%rsp), %xmm4
    movsd %xmm4, 112(%rsp)

    /* SL, SR at 120,128 */
    movsd 256+32(%rsp), %xmm0
    subsd 256+136(%rsp), %xmm0
    movsd 256+88(%rsp), %xmm1
    subsd 256+144(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 120(%rsp)

    movsd 256+32(%rsp), %xmm0
    addsd 256+136(%rsp), %xmm0
    movsd 256+88(%rsp), %xmm1
    addsd 256+144(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 128(%rsp)

    /* UL copy at 136..175 (we need UL available alongside UR etc after freeing old region later) */
    movsd 256+168(%rsp), %xmm0
    movsd %xmm0, 136(%rsp)
    movsd 256+176(%rsp), %xmm0
    movsd %xmm0, 144(%rsp)
    movsd 256+184(%rsp), %xmm0
    movsd %xmm0, 152(%rsp)
    movsd 256+192(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)
    movsd 256+200(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)

    /* also copy scalars uL,vL,wL,pL,uR,vR,wR,pR,EL,ER to new region (176..) so old region can be freed */
    movsd 256+32(%rsp), %xmm0   /* uL */
    movsd %xmm0, 176(%rsp)
    movsd 256+40(%rsp), %xmm0   /* vL */
    movsd %xmm0, 184(%rsp)
    movsd 256+48(%rsp), %xmm0   /* wL */
    movsd %xmm0, 192(%rsp)
    movsd 256+56(%rsp), %xmm0   /* pL */
    movsd %xmm0, 200(%rsp)
    movsd 256+88(%rsp), %xmm0   /* uR */
    movsd %xmm0, 208(%rsp)
    movsd 256+96(%rsp), %xmm0   /* vR */
    movsd %xmm0, 216(%rsp)
    movsd 256+104(%rsp), %xmm0  /* wR */
    movsd %xmm0, 224(%rsp)
    movsd 256+112(%rsp), %xmm0  /* pR */
    movsd %xmm0, 232(%rsp)
    movsd 256+152(%rsp), %xmm0  /* EL */
    movsd %xmm0, 240(%rsp)
    movsd 256+160(%rsp), %xmm0  /* ER */
    movsd %xmm0, 248(%rsp)

    /* now free the old (outer) 256-byte region: shift our frame down */
    /* copy current [rsp..rsp+255] block down by 256 bytes, i.e. to rsp+256..rsp+511,
       then add 256 to rsp. Simplify: just add 256 to rsp pointer conceptually by
       recomputing addressing with -256 offset won't work directly; instead we
       physically move data. */
    lea 0(%rsp), %rsi
    lea 256(%rsp), %rdi
    mov $32, %rcx
.copy_down:
    mov (%rsi), %rax
    mov %rax, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .copy_down
    add $256, %rsp
    /* Now our data that was at [rsp_old + k] for k in 0..255 is now at [rsp + k] again
       (rsp_old = rsp_before_add - 256; after add, rsp_new = rsp_old+256; data copied to
       rsp_old+256+k = rsp_new+k). Good: same layout, at current rsp+0..255. */
    /* old outer-frame (the first 256 sub) data at [rsp+256..511] is now redundant/unused;
       but that's fine, it's just stack space we still own. */

    /* From here on, use offsets 0..255 as: 
       0:UR0 8:UR1 16:UR2 24:UR3 32:UR4
       40:FL0 48:FL1 56:FL2 64:FL3 72:FL4
       80:FR0 88:FR1 96:FR2 104:FR3 112:FR4
       120:SL 128:SR
       136:UL0 144:UL1 152:UL2 160:UL3 168:UL4
       176:uL 184:vL 192:wL 200:pL
       208:uR 216:vR 224:wR 232:pR
       240:EL 248:ER
    */

    /* shock / hybrid check */
    xor %r11, %r11
    mov ARG_HYBRID(%r14), %rax
    test %rax, %rax
    jz .not_hybrid_branch
    mov ARG_SHOCK(%r14), %rdx
    mov (%rdx,%r10,8), %rax
    test %rax, %rax
    jnz .is_shock
    lea 1(%r10), %rcx
    mov (%rdx,%rcx,8), %rax
    test %rax, %rax
    jz .not_hybrid_branch
.is_shock:
    mov $1, %r11
.not_hybrid_branch:

    test %r11, %r11
    jnz .hllc_hybrid

    /* ---- non-hybrid HLLC ---- */
    movsd 120(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .hllc_sl_neg
    movsd 40(%rsp), %xmm0
    movsd 48(%rsp), %xmm1
    movsd 56(%rsp), %xmm2
    movsd 64(%rsp), %xmm3
    movsd 72(%rsp), %xmm4
    jmp .hllc_store
.hllc_sl_neg:
    /* qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    movsd 128(%rsp), %xmm0        /* SR */
    movsd 208(%rsp), %xmm1        /* uR */
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2             /* SR-uR */
    movsd 0(%rsp), %xmm3          /* UR0 = rhoR */
    movsd %xmm3, %xmm4
    mulsd %xmm1, %xmm4
    mulsd %xmm2, %xmm4              /* rhoR*uR*(SR-uR) */
    movsd %xmm3, %xmm5
    mulsd %xmm2, %xmm5               /* rhoR*(SR-uR) */

    movsd 120(%rsp), %xmm6         /* SL */
    movsd 176(%rsp), %xmm7         /* uL */
    movsd %xmm6, %xmm8
    subsd %xmm7, %xmm8               /* SL-uL */
    movsd 136(%rsp), %xmm9          /* UL0 = rhoL */
    movsd %xmm9, %xmm10
    mulsd %xmm7, %xmm10
    mulsd %xmm8, %xmm10               /* rhoL*uL*(SL-uL) */
    movsd %xmm9, %xmm11
    mulsd %xmm8, %xmm11                /* rhoL*(SL-uL) */

    movsd %xmm4, %xmm12
    subsd %xmm10, %xmm12
    addsd 200(%rsp), %xmm12            /* +pL */
    subsd 232(%rsp), %xmm12             /* -pR */
    movsd %xmm5, %xmm13
    subsd %xmm11, %xmm13
    divsd %xmm13, %xmm12
    movsd %xmm12, 256(%rsp)             /* qs (reuse now-free upper region) */

    /* ps = rhoL*(SL-uL)*(qs-uL)+pL */
    movsd %xmm12, %xmm0
    subsd %xmm7, %xmm0
    mulsd %xmm11, %xmm0
    addsd 200(%rsp), %xmm0
    movsd %xmm0, 264(%rsp)                /* ps */

    movsd 256(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .hllc_qs_neg
    /* left side, S=SL */
    movsd 120(%rsp), %xmm14
    movsd 136(%rsp), %xmm0
    movsd 176(%rsp), %xmm1
    movsd 184(%rsp), %xmm2
    movsd 192(%rsp), %xmm3
    movsd 240(%rsp), %xmm4
    movsd 40(%rsp), %xmm5
    movsd 48(%rsp), %xmm6
    movsd 56(%rsp), %xmm7
    movsd 64(%rsp), %xmm8
    movsd 72(%rsp), %xmm9
    movsd 200(%rsp), %xmm10
    jmp .hllc_star
.hllc_qs_neg:
    movsd 128(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .hllc_use_right_S
    movsd 80(%rsp), %xmm0
    movsd 88(%rsp), %xmm1
    movsd 96(%rsp), %xmm2
    movsd 104(%rsp), %xmm3
    movsd 112(%rsp), %xmm4
    jmp .hllc_store
.hllc_use_right_S:
    movsd 128(%rsp), %xmm14
    movsd 0(%rsp), %xmm0
    movsd 208(%rsp), %xmm1
    movsd 216(%rsp), %xmm2
    movsd 224(%rsp), %xmm3
    movsd 248(%rsp), %xmm4
    movsd 80(%rsp), %xmm5
    movsd 88(%rsp), %xmm6
    movsd 96(%rsp), %xmm7
    movsd 104(%rsp), %xmm8
    movsd 112(%rsp), %xmm9
    movsd 232(%rsp), %xmm10
.hllc_star:
    /* xmm0=rho xmm1=u xmm2=v xmm3=w xmm4=E xmm5..9=F xmm10=p xmm14=S ; qs@256 ps@264 */
    movsd 256(%rsp), %xmm11
    movsd %xmm14, %xmm12
    subsd %xmm1, %xmm12          /* S-u */
    movsd %xmm14, %xmm13
    subsd %xmm11, %xmm13          /* S-qs */
    movsd %xmm12, %xmm15
    divsd %xmm13, %xmm15           /* r */

    /* save F and p,u to safe slots before clobbering (272..) */
    movsd %xmm5, 272(%rsp)
    movsd %xmm6, 280(%rsp)
    movsd %xmm7, 288(%rsp)
    movsd %xmm8, 296(%rsp)
    movsd %xmm9, 304(%rsp)
    movsd %xmm10, 312(%rsp)   /* p */
    movsd %xmm1, 320(%rsp)    /* u */
    movsd %xmm14, 328(%rsp)   /* S */
    movsd %xmm13, 336(%rsp)   /* S-qs */
    movsd %xmm15, 344(%rsp)   /* r */

    movsd %xmm0, %xmm12
    mulsd %xmm15, %xmm12            /* rho*r */
    movsd %xmm12, 352(%rsp)          /* star0 */
    movsd 256(%rsp), %xmm13          /* qs */
    movsd %xmm13, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm0, 360(%rsp)            /* star1 = rho*r*qs */
    movsd %xmm2, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm0, 368(%rsp)              /* star2 */
    movsd %xmm3, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm0, 376(%rsp)               /* star3 */

    /* star4 = E*r + (ps*qs - p*u)/(S-qs) */
    movsd 264(%rsp), %xmm0            /* ps */
    mulsd %xmm13, %xmm0                 /* ps*qs */
    movsd 312(%rsp), %xmm1              /* p */
    mulsd 320(%rsp), %xmm1               /* p*u */
    subsd %xmm1, %xmm0
    divsd 336(%rsp), %xmm0
    movsd %xmm4, %xmm1
    mulsd 344(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, 384(%rsp)                /* star4 */

    /* flux_i = F_i + S*(star_i - U_i) */
    movsd 352(%rsp), %xmm0
    subsd %xmm0b_placeholder0, %xmm0 /* placeholder removed below */
.hllc_dummy_fix:
    /* compute properly: U is in xmm0..4 at entry to .hllc_star originally but those regs
       got clobbered; U0..U4 equal (rho,rho*u,rho*v,rho*w,E) which we still have as
       rho (pre-r-mult, lost) -- recompute via r: U_i = star_i corresponds to rho*r etc,
       but original U_i before star transform: rho, rho*u, rho*v, rho*w, E are the values
       we had in xmm0(rho, before *=r), xmm1(u,saved@320), xmm2(v),xmm3(w),xmm4(E).
       We saved rho*r etc as star; need original rho (not multiplied). Let's recompute:
       at label .hllc_star entry, xmm0 held plain rho (not yet multiplied) - we then did
       movsd %xmm0,%xmm12; mulsd r -> xmm12 = rho*r (star0), but xmm0 still holds plain rho!
       Good, xmm0 is unclobbered plain rho. xmm2,xmm3 also still plain v,w. xmm4 still E.
       So U0=xmm0, U1=rho*u (need compute), U2=xmm2, U3=xmm3, U4=xmm4. */
    movsd %xmm0, 392(%rsp)      /* U0 = rho (plain) -- but xmm0 was overwritten above by ps*qs calc! */
    jmp .hllc_recompute
.hllc_recompute:
    nop
.hllc_fluxcalc:
    /* To be safe and correct, recompute U_i directly from the already-saved per-side
       scalars depending on which side was chosen. We know which side via comparing S
       to SL/SR saved at 328. */
    movsd 328(%rsp), %xmm0      /* S */
    movsd 120(%rsp), %xmm1       /* SL */
    comisd %xmm1, %xmm0
    jne .side_is_right
    /* side = left */
    movsd 136(%rsp), %xmm0   /* UL0 */
    movsd 144(%rsp), %xmm1   /* UL1 */
    movsd 152(%rsp), %xmm2   /* UL2 */
    movsd 160(%rsp), %xmm3   /* UL3 */
    movsd 168(%rsp), %xmm4   /* UL4 */
    jmp .side_done
.side_is_right:
    movsd 0(%rsp), %xmm0
    movsd 8(%rsp), %xmm1
    movsd 16(%rsp), %xmm2
    movsd 24(%rsp), %xmm3
    movsd 32(%rsp), %xmm4
.side_done:
    /* flux_i = F_i + S*(star_i - U_i) */
    movsd 352(%rsp), %xmm5
    subsd %xmm0, %xmm5
    mulsd 328(%rsp), %xmm5
    addsd 272(%rsp), %xmm5
    movsd %xmm5, 400(%rsp)         /* flux0 */

    movsd 360(%rsp), %xmm5
    subsd %xmm1, %xmm5
    mulsd 328(%rsp), %xmm5
    addsd 280(%rsp), %xmm5
    movsd %xmm5, 408(%rsp)

    movsd 368(%rsp), %xmm5
    subsd %xmm2, %xmm5
    mulsd 328(%rsp), %xmm5
    addsd 288(%rsp), %xmm5
    movsd %xmm5, 416(%rsp)

    movsd 376(%rsp), %xmm5
    subsd %xmm3, %xmm5
    mulsd 328(%rsp), %xmm5
    addsd 296(%rsp), %xmm5
    movsd %xmm5, 424(%rsp)

    movsd 384(%rsp), %xmm5
    subsd %xmm4, %xmm5
    mulsd 328(%rsp), %xmm5
    addsd 304(%rsp), %xmm5
    movsd %xmm5, 432(%rsp)

    movsd 400(%rsp), %xmm0
    movsd 408(%rsp), %xmm1
    movsd 416(%rsp), %xmm2
    movsd 424(%rsp), %xmm3
    movsd 432(%rsp), %xmm4
    jmp .hllc_store

.hllc_hybrid:
    movsd 120(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jle .hyb_not_sl
    movsd 40(%rsp), %xmm0
    movsd 48(%rsp), %xmm1
    movsd 56(%rsp), %xmm2
    movsd 64(%rsp), %xmm3
    movsd 72(%rsp), %xmm4
    jmp .hllc_store
.hyb_not_sl:
    movsd 128(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jge .hyb_not_sr
    movsd 80(%rsp), %xmm0
    movsd 88(%rsp), %xmm1
    movsd 96(%rsp), %xmm2
    movsd 104(%rsp), %xmm3
    movsd 112(%rsp), %xmm4
    jmp .hllc_store
.hyb_not_sr:
    /* (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) per component */
    movsd 128(%rsp), %xmm15   /* SR */
    movsd 120(%rsp), %xmm14   /* SL */
    movsd %xmm15, %xmm13
    subsd %xmm14, %xmm13        /* SR-SL */
    movsd %xmm15, %xmm12
    mulsd %xmm14, %xmm12          /* SR*SL */
    movsd %xmm13, 256(%rsp)        /* denom */
    movsd %xmm12, 264(%rsp)        /* SR*SL */

    xor %r9, %r9
.hllc_mix_loop:
    cmp $5, %r9
    jge .hllc_mix_done
    mov %r9, %rax
    imul $8, %rax
    movsd 40(%rsp,%rax), %xmm0     /* FL[i] */
    mulsd 128(%rsp), %xmm0
    movsd 80(%rsp,%rax), %xmm1      /* FR[i] */
    mulsd 120(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 0(%rsp,%rax), %xmm2        /* UR[i] */
    movsd 136(%rsp,%rax), %xmm3      /* UL[i] */
    subsd %xmm3, %xmm2                /* UR-UL */
    mulsd 264(%rsp), %xmm2
    addsd %xmm2, %xmm0
    divsd 256(%rsp), %xmm0
    movsd %xmm0, 272(%rsp,%rax)
    inc %r9
    jmp .hllc_mix_loop
.hllc_mix_done:
    movsd 272(%rsp), %xmm0
    movsd 280(%rsp), %xmm1
    movsd 288(%rsp), %xmm2
    movsd 296(%rsp), %xmm3
    movsd 304(%rsp), %xmm4
    jmp .hllc_store

.hllc_store:
    mov 16(%rsp), %rdi
    movsd %xmm0, 0(%rdi)
    movsd %xmm1, 8(%rdi)
    movsd %xmm2, 16(%rdi)
    movsd %xmm3, 24(%rdi)
    movsd %xmm4, 32(%rdi)
    jmp .visc_add

.flux_zero:
    mov 16(%rsp), %rdi
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rdi)
    movsd %xmm0, 8(%rdi)
    movsd %xmm0, 16(%rdi)
    movsd %xmm0, 24(%rdi)
    movsd %xmm0, 32(%rdi)

.visc_add:
    mov 16(%rsp), %rdi            /* flux ptr */
    add $256, %rsp                 /* free the inner scratch (we added 256 earlier via copy-down) */
    add $256, %rsp                 /* free the outer 256 too */

    /* Step 4: viscosity, uses q cells f-1 (A) and f (B) */
    mov ARG_Q(%r14), %rsi
    lea 3(%r10), %rax
    imul $56, %rax
    add %rsi, %rax               /* &q[f-1] */
    mov %r10, %rcx
    add $4, %rcx
    imul $56, %rcx
    add %rsi, %rcx                 /* &q[f] */

    movsd 0(%rax), %xmm0
    movsd 8(%rax), %xmm1
    movsd 16(%rax), %xmm2
    movsd 24(%rax), %xmm3
    movsd 48(%rax), %xmm4

    movsd 0(%rcx), %xmm5
    movsd 8(%rcx), %xmm6
    movsd 16(%rcx), %xmm7
    movsd 24(%rcx), %xmm8
    movsd 48(%rcx), %xmm9

    movsd %xmm1, %xmm10
    subsd %xmm6, %xmm10
    xorpd %xmm11, %xmm11
    maxsd %xmm11, %xmm10
    mulsd ARG_CVISC(%r14), %xmm10   /* nu */

    /* CA4 = 0.5*rhoA*(uA^2+vA^2+wA^2)+eintA */
    movsd 8(%rax), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rax), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 0(%rax), %xmm0
    mulsd .LC05(%rip), %xmm0
    addsd 48(%rax), %xmm0           /* CA4 */

    movsd 8(%rcx), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rcx), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd 24(%rcx), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd 0(%rcx), %xmm1
    mulsd .LC05(%rip), %xmm1
    addsd 48(%rcx), %xmm1            /* CB4 */

    subsd %xmm1, %xmm0                /* CA4-CB4 */
    mulsd %xmm10, %xmm0
    movsd 32(%rdi), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, 32(%rdi)

    movsd 0(%rax), %xmm0
    movsd 0(%rcx), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm10, %xmm0
    movsd 0(%rdi), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 0(%rdi)

    movsd 0(%rax), %xmm0
    mulsd 8(%rax), %xmm0
    movsd 0(%rcx), %xmm1
    mulsd 8(%rcx), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm10, %xmm0
    movsd 8(%rdi), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 8(%rdi)

    movsd 0(%rax), %xmm0
    mulsd 16(%rax), %xmm0
    movsd 0(%rcx), %xmm1
    mulsd 16(%rcx), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm10, %xmm0
    movsd 16(%rdi), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 16(%rdi)

    movsd 0(%rax), %xmm0
    mulsd 24(%rax), %xmm0
    movsd 0(%rcx), %xmm1
    mulsd 24(%rcx), %xmm1
    subsd %xmm1, %xmm0
    mulsd %xmm10, %xmm0
    movsd 24(%rdi), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, 24(%rdi)

    inc %r10
    jmp .face_loop
.face_done:

    mov %rbp, %rax /* no-op, restore proceeding */
    /* restore rsp to just after ARGS_SIZE sub (undo buffer alloc) */
    mov %r14, %rsp
    add $ARGS_SIZE, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 16
.LCABS:      .quad 0x7fffffffffffffff, 0
.LCNEG:      .quad 0x8000000000000000, 0
.LC1:        .double 1.0
.LC2:        .double 2.0
.LC3:        .double 3.0
.LC4:        .double 4.0
.LC5:        .double 5.0
.LC7:        .double 7.0
.LC11:       .double 11.0
.LC05:       .double 0.5
.LC01:       .double 0.1
.LC03:       .double 0.3
.LC06:       .double 0.6
.LC025:      .double 0.25
.LC1312:     .double 1.0833333333333333
.LCINV6:     .double 0.16666666666666666
.LCINV010:   .double 10.0
.LCINV050:   .double 2.0
.LC085:      .double 0.85
.LC075:      .double 0.75
.LCEPS:      .double 1e-99
.LCEPS36:    .double 1e-36

.size spark_faceflux, .-spark_faceflux
