/* spark_faceflux: x86-64 SysV, AT&T syntax */
.text
.globl spark_faceflux
.type spark_faceflux,@function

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

    mov %r15, %rax
    add $2, %rax
    mov %rax, %rbx               /* rbx = count = n+2 */

    /* allocate: flat[count] + qr[count*7] + ql[count*7] doubles = count*15 doubles */
    mov %rbx, %rax
    imul $15, %rax
    imul $8, %rax
    add $31, %rax
    and $-16, %rax
    sub %rax, %rsp
    mov %rsp, %r13                /* r13 = flat base, indexed by (c+1) */

    mov %rbx, %rax
    imul $8, %rax
    lea (%r13,%rax), %r12         /* r12 = qr base, 56 bytes per cell(index c+1) */
    mov %rbx, %rax
    imul $56, %rax
    lea (%r12,%rax), %rbp         /* rbp = ql base */

    /* -------- Step 1: flattening -------- */
    mov $-1, %r10                 /* c */
.Lflat_loop:
    cmp %r15, %r10
    jg .Lflat_done

    movsd .LC1(%rip), %xmm8        /* running min */
    mov $-1, %r11                  /* k */
.Lflat_k_loop:
    cmp $1, %r11
    jg .Lflat_k_done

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

    /* if u_{j+1} < u_{j-1} -> formula, else 1 */
    movsd %xmm6, %xmm0
    comisd %xmm7, %xmm0
    jae .Lflat_val_one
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
    jmp .Lflat_val_done
.Lflat_val_one:
    movsd .LC1(%rip), %xmm0
.Lflat_val_done:
    minsd %xmm0, %xmm8

    inc %r11
    jmp .Lflat_k_loop
.Lflat_k_done:
    mov %r10, %rax
    add $1, %rax
    imul $8, %rax
    movsd %xmm8, (%r13,%rax)

    inc %r10
    jmp .Lflat_loop
.Lflat_done:

    /* -------- Step 2: reconstruction -------- */
    mov $-1, %r10                   /* c */
.Lrecon_c_loop:
    cmp %r15, %r10
    jg .Lrecon_c_done

    mov %r10, %rax
    add $1, %rax
    imul $8, %rax
    movsd (%r13,%rax), %xmm15        /* coeff */

    xor %rcx, %rcx                    /* var */
.Lrecon_v_loop:
    cmp $7, %rcx
    jge .Lrecon_v_done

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

    sub $104, %rsp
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

    /* c1,c2,c3 computed into separate slots to avoid clobbering b1/b2/b3 needed later? not needed later, ok to overwrite */
    movsd 40(%rsp), %xmm5
    addsd .LCEPS36(%rip), %xmm5
    movsd 64(%rsp), %xmm13
    divsd %xmm5, %xmm13
    addsd .LC1(%rip), %xmm13
    movsd %xmm13, 40(%rsp)                   /* c1 */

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

    /* weights right: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3, normalize -> store in 88,96,... new slots */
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
    movsd %xmm13, 88(%rsp)   /* rw1 */
    movsd %xmm14, 96(%rsp)   /* rw2 */
    movsd %xmm6, 72(%rsp)    /* rw3 (reuse later slot ok) */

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
    mulsd 88(%rsp), %xmm0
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
    mulsd 96(%rsp), %xmm1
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
    mulsd 72(%rsp), %xmm1
    addsd %xmm1, %xmm0                       /* xmm0 = right raw */
    movsd %xmm0, 72(%rsp)                     /* store right raw (overwrites rw3, fine) */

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
    movsd %xmm13, 88(%rsp)
    movsd %xmm14, 96(%rsp)
    movsd %xmm6, 48(%rsp)   /* lw3 (b2 slot no longer needed) */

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
    mulsd 88(%rsp), %xmm0
    /* lpoly2 = (2s1+5s2-s3)/6 */
    movsd 8(%rsp), %xmm1
    mulsd .LC2(%rip), %xmm1
    movsd 16(%rsp), %xmm5
    mulsd .LC5(%rip), %xmm5
    addsd %xmm5, %xmm1
    movsd 24(%rsp), %xmm5
    subsd %xmm5, %xmm1
    mulsd .LCINV6(%rip), %xmm1
    mulsd 96(%rsp), %xmm1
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
    mulsd 48(%rsp), %xmm1
    addsd %xmm1, %xmm0                        /* left raw */
    movsd %xmm0, 80(%rsp)                      /* left raw */

    /* mix right with s2 */
    movsd 72(%rsp), %xmm0      /* right raw */
    movsd 16(%rsp), %xmm2       /* s2 */
    movsd %xmm0, %xmm1
    mulsd %xmm15, %xmm1
    movsd .LC1(%rip), %xmm5
    subsd %xmm15, %xmm5
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    addsd %xmm7, %xmm1
    movsd %xmm1, 72(%rsp)                      /* right_mixed */

    /* mix left with s2 */
    movsd 80(%rsp), %xmm0       /* left raw */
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
    ja .Lrecon_keep
    movsd %xmm2, %xmm0
    movsd %xmm2, %xmm1
.Lrecon_keep:

    /* clamps: var 0 = density, var 4 = pressure */
    cmp $0, %rcx
    jne .Lrecon_notdens
    movsd ARG_SMALLD(%r14), %xmm5
    maxsd %xmm5, %xmm0
    maxsd %xmm5, %xmm1
    jmp .Lrecon_store
.Lrecon_notdens:
    cmp $4, %rcx
    jne .Lrecon_store
    movsd ARG_SMALLP(%r14), %xmm5
    maxsd %xmm5, %xmm0
    maxsd %xmm5, %xmm1
.Lrecon_store:
    add $104, %rsp

    mov %r10, %rax
    add $1, %rax
    imul $56, %rax
    mov %rcx, %rdx
    imul $8, %rdx
    add %rdx, %rax
    movsd %xmm0, (%r12,%rax)
    movsd %xmm1, (%rbp,%rax)

    inc %rcx
    jmp .Lrecon_v_loop
.Lrecon_v_done:
    inc %r10
    jmp .Lrecon_c_loop
.Lrecon_c_done:

    /* -------- Step 3 & 4: loop over faces f = 0..n -------- */
    xor %r10, %r10
.Lface_loop:
    cmp %r15, %r10
    jg .Lface_done

    mov %r10, %rax
    imul $56, %rax
    lea (%r12,%rax), %r8          /* left state ptr: qr[f] (cell f-1's right value, index (f-1)+1=f) */
    mov %r10, %rax
    add $1, %rax
    imul $56, %rax
    lea (%rbp,%rax), %r9          /* right state ptr: ql[f+1] (cell f's left value, index f+1) */

    mov ARG_FLUX(%r14), %rdi
    mov %r10, %rax
    imul $40, %rax
    add %rax, %rdi                 /* &flux[5*f] */

    sub $512, %rsp
    mov %rdi, 16(%rsp)             /* flux ptr, offset layout below */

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

    /* tiny check: if any of the two densities or two pressures is >0 and < tiny */
    movsd ARG_TINY(%r14), %xmm14
    xorpd %xmm15, %xmm15
    xor %r11, %r11

    movsd 24(%rsp), %xmm0
    comisd %xmm15, %xmm0
    jbe .Ltchk1
    comisd %xmm14, %xmm0
    jae .Ltchk1
    mov $1, %r11
.Ltchk1:
    movsd 80(%rsp), %xmm0
    comisd %xmm15, %xmm0
    jbe .Ltchk2
    comisd %xmm14, %xmm0
    jae .Ltchk2
    mov $1, %r11
.Ltchk2:
    movsd 56(%rsp), %xmm0
    comisd %xmm15, %xmm0
    jbe .Ltchk3
    comisd %xmm14, %xmm0
    jae .Ltchk3
    mov $1, %r11
.Ltchk3:
    movsd 112(%rsp), %xmm0
    comisd %xmm15, %xmm0
    jbe .Ltchk4
    comisd %xmm14, %xmm0
    jae .Ltchk4
    mov $1, %r11
.Ltchk4:
    test %r11, %r11
    jnz .Lflux_zero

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

    /* UL = (rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL) at 168..200 */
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

    /* UR at 208..240 */
    movsd 80(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)
    movsd 80(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)
    movsd 80(%rsp), %xmm0
    mulsd 96(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)
    movsd 80(%rsp), %xmm0
    mulsd 104(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)
    movsd 160(%rsp), %xmm0
    movsd %xmm0, 240(%rsp)

    /* FL at 248..280: (rhoL*uL, rhoL*uL*uL+pL, rhoL*uL*vL, rhoL*uL*wL, (EL+pL)*uL) */
    movsd 176(%rsp), %xmm0        /* rhoL*uL */
    movsd %xmm0, 248(%rsp)
    movsd 24(%rsp), %xmm1
    mulsd 32(%rsp), %xmm1
    mulsd 32(%rsp), %xmm1
    addsd 56(%rsp), %xmm1
    movsd %xmm1, 256(%rsp)
    movsd 248(%rsp), %xmm2
    mulsd 40(%rsp), %xmm2
    movsd %xmm2, 264(%rsp)
    movsd 248(%rsp), %xmm3
    mulsd 48(%rsp), %xmm3
    movsd %xmm3, 272(%rsp)
    movsd 152(%rsp), %xmm4
    addsd 56(%rsp), %xmm4
    mulsd 32(%rsp), %xmm4
    movsd %xmm4, 280(%rsp)

    /* FR at 288..320 */
    movsd 216(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)
    movsd 80(%rsp), %xmm1
    mulsd 88(%rsp), %xmm1
    mulsd 88(%rsp), %xmm1
    addsd 112(%rsp), %xmm1
    movsd %xmm1, 296(%rsp)
    movsd 288(%rsp), %xmm2
    mulsd 96(%rsp), %xmm2
    movsd %xmm2, 304(%rsp)
    movsd 288(%rsp), %xmm3
    mulsd 104(%rsp), %xmm3
    movsd %xmm3, 312(%rsp)
    movsd 160(%rsp), %xmm4
    addsd 112(%rsp), %xmm4
    mulsd 88(%rsp), %xmm4
    movsd %xmm4, 320(%rsp)

    /* SL, SR at 328,336 */
    movsd 32(%rsp), %xmm0
    subsd 136(%rsp), %xmm0
    movsd 88(%rsp), %xmm1
    subsd 144(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 328(%rsp)

    movsd 32(%rsp), %xmm0
    addsd 136(%rsp), %xmm0
    movsd 88(%rsp), %xmm1
    addsd 144(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 336(%rsp)

    /* shock / hybrid check */
    xor %r11, %r11
    mov ARG_HYBRID(%r14), %rax
    test %rax, %rax
    jz .Lnot_hybrid_branch
    mov ARG_SHOCK(%r14), %rdx
    mov (%rdx,%r10,8), %rax       /* shock[f-1+1] = shock[f] */
    test %rax, %rax
    jnz .Lis_shock
    lea 1(%r10), %rcx
    mov (%rdx,%rcx,8), %rax       /* shock[f+1] */
    test %rax, %rax
    jz .Lnot_hybrid_branch
.Lis_shock:
    mov $1, %r11
.Lnot_hybrid_branch:

    test %r11, %r11
    jnz .Lhllc_hybrid

    /* ---- non-hybrid HLLC ---- */
    movsd 328(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lhllc_sl_neg
    movsd 248(%rsp), %xmm0
    movsd 256(%rsp), %xmm1
    movsd 264(%rsp), %xmm2
    movsd 272(%rsp), %xmm3
    movsd 280(%rsp), %xmm4
    jmp .Lhllc_store
.Lhllc_sl_neg:
    /* qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL)) */
    movsd 336(%rsp), %xmm0        /* SR */
    movsd 88(%rsp), %xmm1          /* uR */
    movsd %xmm0, %xmm2
    subsd %xmm1, %xmm2             /* SR-uR */
    movsd 80(%rsp), %xmm3          /* rhoR */
    movsd %xmm3, %xmm4
    mulsd %xmm1, %xmm4
    mulsd %xmm2, %xmm4              /* rhoR*uR*(SR-uR) */
    movsd %xmm3, %xmm5
    mulsd %xmm2, %xmm5               /* rhoR*(SR-uR) */

    movsd 328(%rsp), %xmm6         /* SL */
    movsd 32(%rsp), %xmm7           /* uL */
    movsd %xmm6, %xmm8
    subsd %xmm7, %xmm8               /* SL-uL */
    movsd 24(%rsp), %xmm9           /* rhoL */
    movsd %xmm9, %xmm10
    mulsd %xmm7, %xmm10
    mulsd %xmm8, %xmm10               /* rhoL*uL*(SL-uL) */
    movsd %xmm9, %xmm11
    mulsd %xmm8, %xmm11                /* rhoL*(SL-uL) */

    movsd %xmm4, %xmm12
    subsd %xmm10, %xmm12
    addsd 56(%rsp), %xmm12            /* +pL */
    subsd 112(%rsp), %xmm12             /* -pR */
    movsd %xmm5, %xmm13
    subsd %xmm11, %xmm13
    divsd %xmm13, %xmm12
    movsd %xmm12, 344(%rsp)             /* qs */

    /* ps = rhoL*(SL-uL)*(qs-uL)+pL */
    movsd %xmm12, %xmm0
    subsd %xmm7, %xmm0
    mulsd %xmm11, %xmm0
    addsd 56(%rsp), %xmm0
    movsd %xmm0, 352(%rsp)                /* ps */

    movsd 344(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jb .Lhllc_qs_neg
    /* left side, S=SL */
    movsd 328(%rsp), %xmm0        /* S */
    movsd %xmm0, 360(%rsp)
    movsd 168(%rsp), %xmm0        /* U0 */
    movsd 176(%rsp), %xmm1        /* U1 */
    movsd 184(%rsp), %xmm2        /* U2 */
    movsd 192(%rsp), %xmm3        /* U3 */
    movsd 200(%rsp), %xmm4        /* U4 */
    movsd 248(%rsp), %xmm5        /* F0 */
    movsd 256(%rsp), %xmm6        /* F1 */
    movsd 264(%rsp), %xmm7        /* F2 */
    movsd 272(%rsp), %xmm8        /* F3 */
    movsd 280(%rsp), %xmm9        /* F4 */
    movsd 56(%rsp), %xmm10        /* p */
    movsd 32(%rsp), %xmm11        /* u */
    jmp .Lhllc_star
.Lhllc_qs_neg:
    movsd 336(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lhllc_use_right_S
    movsd 288(%rsp), %xmm0
    movsd 296(%rsp), %xmm1
    movsd 304(%rsp), %xmm2
    movsd 312(%rsp), %xmm3
    movsd 320(%rsp), %xmm4
    jmp .Lhllc_store
.Lhllc_use_right_S:
    movsd 336(%rsp), %xmm0
    movsd %xmm0, 360(%rsp)
    movsd 208(%rsp), %xmm0        /* U0 */
    movsd 216(%rsp), %xmm1
    movsd 224(%rsp), %xmm2
    movsd 232(%rsp), %xmm3
    movsd 240(%rsp), %xmm4
    movsd 288(%rsp), %xmm5
    movsd 296(%rsp), %xmm6
    movsd 304(%rsp), %xmm7
    movsd 312(%rsp), %xmm8
    movsd 320(%rsp), %xmm9
    movsd 112(%rsp), %xmm10
    movsd 88(%rsp), %xmm11
.Lhllc_star:
    /* xmm0..4 = U, xmm5..9 = F, xmm10=p, xmm11=u ; S@360, qs@344, ps@352 */
    movsd %xmm0, 368(%rsp)
    movsd %xmm1, 376(%rsp)
    movsd %xmm2, 384(%rsp)
    movsd %xmm3, 392(%rsp)
    movsd %xmm4, 400(%rsp)
    movsd %xmm5, 408(%rsp)
    movsd %xmm6, 416(%rsp)
    movsd %xmm7, 424(%rsp)
    movsd %xmm8, 432(%rsp)
    movsd %xmm9, 440(%rsp)
    movsd %xmm10, 448(%rsp)   /* p */
    movsd %xmm11, 456(%rsp)   /* u */

    movsd 360(%rsp), %xmm12   /* S */
    movsd %xmm12, %xmm13
    subsd %xmm11, %xmm13       /* S-u */
    movsd %xmm12, %xmm14
    subsd 344(%rsp), %xmm14     /* S-qs */
    movsd %xmm13, %xmm15
    divsd %xmm14, %xmm15          /* r */
    movsd %xmm14, 464(%rsp)       /* S-qs */
    movsd %xmm15, 472(%rsp)       /* r */

    /* star0 = U0*r */
    movsd 368(%rsp), %xmm0
    mulsd %xmm15, %xmm0
    movsd %xmm0, 480(%rsp)
    /* star1 = U0*r*qs */
    movsd 344(%rsp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, 488(%rsp)
    /* star2 = U2*r */
    movsd 384(%rsp), %xmm2
    mulsd %xmm15, %xmm2
    movsd %xmm2, 496(%rsp)
    /* star3 = U3*r */
    movsd 392(%rsp), %xmm3
    mulsd %xmm15, %xmm3
    movsd %xmm3, 504(%rsp)
    /* star4 = U4*r + (ps*qs - p*u)/(S-qs) */
    movsd 352(%rsp), %xmm4   /* ps */
    mulsd 344(%rsp), %xmm4     /* ps*qs */
    movsd 448(%rsp), %xmm5     /* p */
    mulsd 456(%rsp), %xmm5      /* p*u */
    subsd %xmm5, %xmm4
    divsd 464(%rsp), %xmm4
    movsd 400(%rsp), %xmm5     /* U4 */
    mulsd %xmm15, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, 512(%rsp)

    /* flux_i = F_i + S*(star_i - U_i) */
    movsd 480(%rsp), %xmm0
    subsd 368(%rsp), %xmm0
    mulsd 360(%rsp), %xmm0
    addsd 408(%rsp), %xmm0

    movsd 488(%rsp), %xmm1
    subsd 376(%rsp), %xmm1
    mulsd 360(%rsp), %xmm1
    addsd 416(%rsp), %xmm1

    movsd 496(%rsp), %xmm2
    subsd 384(%rsp), %xmm2
    mulsd 360(%rsp), %xmm2
    addsd 424(%rsp), %xmm2

    movsd 504(%rsp), %xmm3
    subsd 392(%rsp), %xmm3
    mulsd 360(%rsp), %xmm3
    addsd 432(%rsp), %xmm3

    movsd 512(%rsp), %xmm4
    subsd 400(%rsp), %xmm4
    mulsd 360(%rsp), %xmm4
    addsd 440(%rsp), %xmm4
    jmp .Lhllc_store

.Lhllc_hybrid:
    movsd 328(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .Lhyb_not_sl
    movsd 248(%rsp), %xmm0
    movsd 256(%rsp), %xmm1
    movsd 264(%rsp), %xmm2
    movsd 272(%rsp), %xmm3
    movsd 280(%rsp), %xmm4
    jmp .Lhllc_store
.Lhyb_not_sl:
    movsd 336(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lhyb_not_sr
    movsd 288(%rsp), %xmm0
    movsd 296(%rsp), %xmm1
    movsd 304(%rsp), %xmm2
    movsd 312(%rsp), %xmm3
    movsd 320(%rsp), %xmm4
    jmp .Lhllc_store
.Lhyb_not_sr:
    /* (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) per component */
    movsd 336(%rsp), %xmm15   /* SR */
    movsd 328(%rsp), %xmm14   /* SL */
    movsd %xmm15, %xmm13
    subsd %xmm14, %xmm13        /* SR-SL */
    movsd %xmm15, %xmm12
    mulsd %xmm14, %xmm12          /* SR*SL */
    movsd %xmm13, 344(%rsp)        /* denom */
    movsd %xmm12, 352(%rsp)        /* SR*SL */

    xor %r9, %r9
.Lhllc_mix_loop:
    cmp $5, %r9
    jge .Lhllc_mix_done
    mov %r9, %rax
    imul $8, %rax
    movsd 248(%rsp,%rax), %xmm0     /* FL[i] */
    mulsd 336(%rsp), %xmm0
    movsd 288(%rsp,%rax), %xmm1      /* FR[i] */
    mulsd 328(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movsd 208(%rsp,%rax), %xmm2        /* UR[i] */
    movsd 168(%rsp,%rax), %xmm3      /* UL[i] */
    subsd %xmm3, %xmm2                /* UR-UL */
    mulsd 352(%rsp), %xmm2
    addsd %xmm2, %xmm0
    divsd 344(%rsp), %xmm0
    movsd %xmm0, 368(%rsp,%rax)
    inc %r9
    jmp .Lhllc_mix_loop
.Lhllc_mix_done:
    movsd 368(%rsp), %xmm0
    movsd 376(%rsp), %xmm1
    movsd 384(%rsp), %xmm2
    movsd 392(%rsp), %xmm3
    movsd 400(%rsp), %xmm4
    jmp .Lhllc_store

.Lhllc_store:
    mov 16(%rsp), %rdi
    movsd %xmm0, 0(%rdi)
    movsd %xmm1, 8(%rdi)
    movsd %xmm2, 16(%rdi)
    movsd %xmm3, 24(%rdi)
    movsd %xmm4, 32(%rdi)
    jmp .Lvisc_add

.Lflux_zero:
    mov 16(%rsp), %rdi
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rdi)
    movsd %xmm0, 8(%rdi)
    movsd %xmm0, 16(%rdi)
    movsd %xmm0, 24(%rdi)
    movsd %xmm0, 32(%rdi)

.Lvisc_add:
    mov 16(%rsp), %rdi            /* flux ptr */
    add $512, %rsp

    /* Step 4: viscosity, uses q cells f-1 (A) and f (B) */
    mov ARG_Q(%r14), %rsi
    lea 3(%r10), %rax
    imul $56, %rax
    add %rsi, %rax               /* &q[f-1] */
    mov %r10, %rcx
    add $4, %rcx
    imul $56, %rcx
    add %rsi, %rcx                 /* &q[f] */

    movsd 8(%rax), %xmm10
    movsd 8(%rcx), %xmm11
    movsd %xmm10, %xmm0
    subsd %xmm11, %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd ARG_CVISC(%r14), %xmm0   /* nu */
    movsd %xmm0, %xmm10             /* keep nu in xmm10 */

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
    jmp .Lface_loop
.Lface_done:

    mov %r14, %rsp
    add $ARGS_SIZE, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
.size spark_faceflux, .-spark_faceflux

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
