/* spark_riemann: HLLE/HLLC Riemann solver, x86-64 SysV, AT&T syntax */
.text
.globl spark_riemann
.type spark_riemann,@function

/*
void spark_riemann(long n, const double *qm, const double *qp,
                    const long *shock, long hybrid, double tiny,
                    double *flux)
*/

.equ ST_RHO, 0
.equ ST_U,   8
.equ ST_V,   16
.equ ST_W,   24
.equ ST_P,   32
.equ ST_G,   40
.equ ST_RE,  48

.p2align 4
spark_riemann:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $360, %rsp
    /* Stack layout (relative to rsp after this sub):
       0..335  : scratch state buffer (see below)
       336     : tiny
       344     : n  (saved, callee-saved reg usage avoided for args)
       352     : flux pointer saved (not needed, we keep in reg)
    */

    /* Save args we need to keep across the whole function in callee-saved regs:
       rbp = n
       rbx = qm
       r12 = qp
       r13 = shock
       r14 = hybrid
       r15 = flux
       tiny -> stored on stack at 336(%rsp)
    */
    mov %rdi, %rbp
    mov %rsi, %rbx
    mov %rdx, %r12
    mov %rcx, %r13
    mov %r8,  %r14
    mov %r9,  %r15
    movsd %xmm0, 336(%rsp)

    xor %r10, %r10        /* f = 0 */

.Lface_loop:
    cmp %r10, %rbp
    jl .Lface_done        /* if f > n, done (loop while f <= n) */

    /* L pointer = qp + 7*f*8 */
    mov %r10, %r9
    imul $56, %r9, %r9
    lea (%r12, %r9), %r9   /* L pointer, r9 free now (flux saved in r15) */
    mov %r9, %r8           /* keep L ptr in r8 */

    /* R pointer = qm + 7*(f+1)*8 */
    lea 1(%r10), %r9
    imul $56, %r9, %r9
    lea (%rbx, %r9), %r9    /* R pointer in r9 */

    /* now r8 = L ptr, r9 = R ptr */

    /* tiny check */
    movsd 336(%rsp), %xmm15   /* tiny */
    xorpd %xmm7, %xmm7
    xor %eax, %eax

    movsd ST_RHO(%r8), %xmm0
    comisd %xmm7, %xmm0
    jbe .Lchk1
    comisd %xmm0, %xmm15
    jbe .Lchk1
    mov $1, %eax
.Lchk1:
    test %eax, %eax
    jnz .Lzero_flux

    movsd ST_RHO(%r9), %xmm0
    comisd %xmm7, %xmm0
    jbe .Lchk2
    comisd %xmm0, %xmm15
    jbe .Lchk2
    mov $1, %eax
.Lchk2:
    test %eax, %eax
    jnz .Lzero_flux

    movsd ST_P(%r8), %xmm0
    comisd %xmm7, %xmm0
    jbe .Lchk3
    comisd %xmm0, %xmm15
    jbe .Lchk3
    mov $1, %eax
.Lchk3:
    test %eax, %eax
    jnz .Lzero_flux

    movsd ST_P(%r9), %xmm0
    comisd %xmm7, %xmm0
    jbe .Lchk4
    comisd %xmm0, %xmm15
    jbe .Lchk4
    mov $1, %eax
.Lchk4:
    test %eax, %eax
    jnz .Lzero_flux

    jmp .Lstate_recompute

.Lzero_flux:
    mov %r10, %rax
    imul $40, %rax, %rax
    lea (%r15, %rax), %rcx
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rcx)
    movsd %xmm0, 8(%rcx)
    movsd %xmm0, 16(%rcx)
    movsd %xmm0, 24(%rcx)
    movsd %xmm0, 32(%rcx)
    jmp .Lnext_face

.Lstate_recompute:
    /* Scratch buffer at 0(%rsp)..335(%rsp):
       0: rhoL,8:uL,16:vL,24:wL,32:pL,40:gL,48:reL
       56: rhoR,64:uR,72:vR,80:wR,88:pR,96:gR,104:reR
       112: cL,120:cR,128:SL,136:SR
       144: EL,152:ER
       160: UL(40) ->160..200
       200: FL(40) ->200..240
       240: UR(40) ->240..280
       280: FR(40) ->280..320
       320: qs, 328: ps
    */

    movsd ST_RHO(%r8), %xmm0
    movsd %xmm0, 0(%rsp)
    movsd ST_U(%r8), %xmm0
    movsd %xmm0, 8(%rsp)
    movsd ST_V(%r8), %xmm0
    movsd %xmm0, 16(%rsp)
    movsd ST_W(%r8), %xmm0
    movsd %xmm0, 24(%rsp)
    movsd ST_P(%r8), %xmm0
    movsd %xmm0, 32(%rsp)
    movsd ST_G(%r8), %xmm0
    movsd %xmm0, 40(%rsp)
    movsd ST_RE(%r8), %xmm0
    movsd %xmm0, 48(%rsp)

    movsd ST_RHO(%r9), %xmm0
    movsd %xmm0, 56(%rsp)
    movsd ST_U(%r9), %xmm0
    movsd %xmm0, 64(%rsp)
    movsd ST_V(%r9), %xmm0
    movsd %xmm0, 72(%rsp)
    movsd ST_W(%r9), %xmm0
    movsd %xmm0, 80(%rsp)
    movsd ST_P(%r9), %xmm0
    movsd %xmm0, 88(%rsp)
    movsd ST_G(%r9), %xmm0
    movsd %xmm0, 96(%rsp)
    movsd ST_RE(%r9), %xmm0
    movsd %xmm0, 104(%rsp)

    /* c_L = sqrt(gL*pL/rhoL) */
    movsd 40(%rsp), %xmm0
    mulsd 32(%rsp), %xmm0
    divsd 0(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 112(%rsp)

    movsd 96(%rsp), %xmm0
    mulsd 88(%rsp), %xmm0
    divsd 56(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, 120(%rsp)

    /* SL = min(uL-cL, uR-cR) */
    movsd 8(%rsp), %xmm0
    subsd 112(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    subsd 120(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, 128(%rsp)

    /* SR = max(uL+cL, uR+cR) */
    movsd 8(%rsp), %xmm0
    addsd 112(%rsp), %xmm0
    movsd 64(%rsp), %xmm1
    addsd 120(%rsp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, 136(%rsp)

    /* EL = 0.5*rhoL*(uL^2+vL^2+wL^2) + reL */
    movsd 8(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 16(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 24(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 0(%rsp), %xmm0
    mulsd .LC_half(%rip), %xmm0
    addsd 48(%rsp), %xmm0
    movsd %xmm0, 144(%rsp)

    movsd 64(%rsp), %xmm0
    mulsd %xmm0, %xmm0
    movsd 72(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd 80(%rsp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd 56(%rsp), %xmm0
    mulsd .LC_half(%rip), %xmm0
    addsd 104(%rsp), %xmm0
    movsd %xmm0, 152(%rsp)

    /* UL */
    movsd 0(%rsp), %xmm0
    movsd %xmm0, 160(%rsp)
    movsd 0(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 168(%rsp)
    movsd 0(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm0, 176(%rsp)
    movsd 0(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 184(%rsp)
    movsd 144(%rsp), %xmm0
    movsd %xmm0, 192(%rsp)

    /* FL */
    movsd 168(%rsp), %xmm0
    movsd %xmm0, 200(%rsp)
    movsd 168(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 208(%rsp)
    movsd 168(%rsp), %xmm0
    mulsd 16(%rsp), %xmm0
    movsd %xmm0, 216(%rsp)
    movsd 168(%rsp), %xmm0
    mulsd 24(%rsp), %xmm0
    movsd %xmm0, 224(%rsp)
    movsd 144(%rsp), %xmm0
    addsd 32(%rsp), %xmm0
    mulsd 8(%rsp), %xmm0
    movsd %xmm0, 232(%rsp)

    /* UR */
    movsd 56(%rsp), %xmm0
    movsd %xmm0, 240(%rsp)
    movsd 56(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 248(%rsp)
    movsd 56(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 256(%rsp)
    movsd 56(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 264(%rsp)
    movsd 152(%rsp), %xmm0
    movsd %xmm0, 272(%rsp)

    /* FR */
    movsd 248(%rsp), %xmm0
    movsd %xmm0, 280(%rsp)
    movsd 248(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    addsd 88(%rsp), %xmm0
    movsd %xmm0, 288(%rsp)
    movsd 248(%rsp), %xmm0
    mulsd 72(%rsp), %xmm0
    movsd %xmm0, 296(%rsp)
    movsd 248(%rsp), %xmm0
    mulsd 80(%rsp), %xmm0
    movsd %xmm0, 304(%rsp)
    movsd 152(%rsp), %xmm0
    addsd 88(%rsp), %xmm0
    mulsd 64(%rsp), %xmm0
    movsd %xmm0, 312(%rsp)

    /* decide hybrid shock condition */
    test %r14, %r14
    jz .Lhllc

    /* shock[f-1] = shock + f*8 ; shock[f] = shock + (f+1)*8 */
    mov (%r13, %r10, 8), %rax
    lea 1(%r10), %rcx
    mov (%r13, %rcx, 8), %rcx
    or %rcx, %rax
    jz .Lhllc

    /* HLLE */
    movsd 128(%rsp), %xmm0   /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    ja .Lhlle_FL

    movsd 136(%rsp), %xmm0   /* SR */
    comisd %xmm0, %xmm1      /* want SR<0, i.e. 0>SR */
    ja .Lhlle_FR

    /* general: F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL) */
    movsd 136(%rsp), %xmm15
    movsd 128(%rsp), %xmm14
    movsd %xmm15, %xmm13
    subsd %xmm14, %xmm13      /* denom = SR - SL */
    mov %r10, %rax
    imul $40, %rax, %rax
    lea (%r15, %rax), %rcx     /* flux dest */

    xor %r11, %r11
.Lhlle_comp_loop:
    movsd 200(%rsp,%r11,8), %xmm0
    mulsd %xmm15, %xmm0
    movsd 280(%rsp,%r11,8), %xmm1
    mulsd %xmm14, %xmm1
    subsd %xmm1, %xmm0
    movsd 240(%rsp,%r11,8), %xmm2
    subsd 160(%rsp,%r11,8), %xmm2
    mulsd %xmm15, %xmm2
    mulsd %xmm14, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm13, %xmm0
    movsd %xmm0, (%rcx,%r11,8)
    inc %r11
    cmp $5, %r11
    jl .Lhlle_comp_loop
    jmp .Lnext_face

.Lhlle_FL:
    mov %r10, %rax
    imul $40, %rax, %rax
    lea (%r15, %rax), %rcx
    xor %r11, %r11
.Lcopy_fl1:
    movsd 200(%rsp,%r11,8), %xmm0
    movsd %xmm0, (%rcx,%r11,8)
    inc %r11
    cmp $5, %r11
    jl .Lcopy_fl1
    jmp .Lnext_face

.Lhlle_FR:
    mov %r10, %rax
    imul $40, %rax, %rax
    lea (%r15, %rax), %rcx
    xor %r11, %r11
.Lcopy_fr1:
    movsd 280(%rsp,%r11,8), %xmm0
    movsd %xmm0, (%rcx,%r11,8)
    inc %r11
    cmp $5, %r11
    jl .Lcopy_fr1
    jmp .Lnext_face

.Lhllc:
    movsd 128(%rsp), %xmm0   /* SL */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lhllc_FL

    /* num = rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR */
    movsd 136(%rsp), %xmm0
    subsd 64(%rsp), %xmm0
    movsd 56(%rsp), %xmm1
    mulsd 64(%rsp), %xmm1
    mulsd %xmm0, %xmm1

    movsd 128(%rsp), %xmm2
    subsd 8(%rsp), %xmm2
    movsd 0(%rsp), %xmm3
    mulsd 8(%rsp), %xmm3
    mulsd %xmm2, %xmm3

    subsd %xmm3, %xmm1
    addsd 32(%rsp), %xmm1
    subsd 88(%rsp), %xmm1

    /* denom = rhoR*(SR-uR) - rhoL*(SL-uL) */
    movsd 136(%rsp), %xmm4
    subsd 64(%rsp), %xmm4
    mulsd 56(%rsp), %xmm4

    movsd 128(%rsp), %xmm5
    subsd 8(%rsp), %xmm5
    mulsd 0(%rsp), %xmm5

    subsd %xmm5, %xmm4
    divsd %xmm4, %xmm1
    movsd %xmm1, 320(%rsp)   /* qs */

    /* ps = rhoL*(SL-uL)*(qs-uL) + pL ; xmm5 = rhoL*(SL-uL) */
    movsd 320(%rsp), %xmm0
    subsd 8(%rsp), %xmm0
    mulsd %xmm5, %xmm0
    addsd 32(%rsp), %xmm0
    movsd %xmm0, 328(%rsp)   /* ps */

    movsd 320(%rsp), %xmm0   /* qs */
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jae .Lhllc_useL

    movsd 136(%rsp), %xmm0
    comisd %xmm1, %xmm0
    jae .Lhllc_useR

    jmp .Lhllc_FR

.Lhllc_useL:
    xor %r11, %r11           /* state base offset */
    mov $160, %rcx            /* U base */
    mov $200, %rdx             /* F base */
    movsd 128(%rsp), %xmm6     /* S = SL */
    jmp .Lhllc_cont

.Lhllc_useR:
    mov $56, %r11
    mov $240, %rcx
    mov $280, %rdx
    movsd 136(%rsp), %xmm6     /* S = SR */
    jmp .Lhllc_cont

.Lhllc_cont:
    /* r11 = state base, rcx = U base, rdx = F base, xmm6 = S */
    movsd %xmm6, %xmm8
    subsd 8(%rsp,%r11), %xmm8    /* S - uK */

    movsd %xmm6, %xmm7
    subsd 320(%rsp), %xmm7       /* d = S - qs */

    movsd 0(%rsp,%r11), %xmm9    /* rhoK */
    movsd %xmm9, %xmm10
    mulsd %xmm8, %xmm10
    movsd %xmm10, %xmm11
    divsd %xmm7, %xmm11          /* Us0 */

    movsd %xmm11, %xmm12          /* Us0 */
    movsd 320(%rsp), %xmm13       /* qs */
    movsd %xmm12, %xmm1
    mulsd %xmm13, %xmm1           /* Us1 */

    movsd 16(%rsp,%r11), %xmm2
    mulsd %xmm9, %xmm2
    mulsd %xmm8, %xmm2
    divsd %xmm7, %xmm2            /* Us2 */

    movsd 24(%rsp,%r11), %xmm3
    mulsd %xmm9, %xmm3
    mulsd %xmm8, %xmm3
    divsd %xmm7, %xmm3            /* Us3 */

    cmp $0, %r11
    je .Luse_EL
    movsd 152(%rsp), %xmm4
    jmp .Lgot_E
.Luse_EL:
    movsd 144(%rsp), %xmm4
.Lgot_E:
    mulsd %xmm8, %xmm4
    divsd %xmm7, %xmm4             /* EK*(S-uK)/d */

    movsd 328(%rsp), %xmm5
    mulsd %xmm13, %xmm5
    movsd 32(%rsp,%r11), %xmm14
    movsd 8(%rsp,%r11), %xmm15
    mulsd %xmm14, %xmm15
    subsd %xmm15, %xmm5
    divsd %xmm7, %xmm5
    addsd %xmm5, %xmm4             /* Us4 */

    mov %r10, %r9
    imul $40, %r9, %r9
    lea (%r15, %r9), %r9           /* flux dest ptr (r9 free, L/R ptrs not needed now) */

    movsd %xmm12, %xmm0
    subsd 0(%rsp,%rcx), %xmm0
    mulsd %xmm6, %xmm0
    addsd 0(%rsp,%rdx), %xmm0
    movsd %xmm0, 0(%r9)

    movsd %xmm1, %xmm0
    subsd 8(%rsp,%rcx), %xmm0
    mulsd %xmm6, %xmm0
    addsd 8(%rsp,%rdx), %xmm0
    movsd %xmm0, 8(%r9)

    movsd %xmm2, %xmm0
    subsd 16(%rsp,%rcx), %xmm0
    mulsd %xmm6, %xmm0
    addsd 16(%rsp,%rdx), %xmm0
    movsd %xmm0, 16(%r9)

    movsd %xmm3, %xmm0
    subsd 24(%rsp,%rcx), %xmm0
    mulsd %xmm6, %xmm0
    addsd 24(%rsp,%rdx), %xmm0
    movsd %xmm0, 24(%r9)

    movsd %xmm4, %xmm0
    subsd 32(%rsp,%rcx), %xmm0
    mulsd %xmm6, %xmm0
    addsd 32(%rsp,%rdx), %xmm0
    movsd %xmm0, 32(%r9)

    jmp .Lnext_face

.Lhllc_FL:
    mov %r10, %rax
    imul $40, %rax, %rax
    lea (%r15, %rax), %rcx
    xor %r11, %r11
.Lcopy_hfl:
    movsd 200(%rsp,%r11,8), %xmm0
    movsd %xmm0, (%rcx,%r11,8)
    inc %r11
    cmp $5, %r11
    jl .Lcopy_hfl
    jmp .Lnext_face

.Lhllc_FR:
    mov %r10, %rax
    imul $40, %rax, %rax
    lea (%r15, %rax), %rcx
    xor %r11, %r11
.Lcopy_hfr:
    movsd 280(%rsp,%r11,8), %xmm0
    movsd %xmm0, (%rcx,%r11,8)
    inc %r11
    cmp $5, %r11
    jl .Lcopy_hfr
    jmp .Lnext_face

.Lnext_face:
    inc %r10
    jmp .Lface_loop

.Lface_done:
    add $360, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.Lend_spark_riemann:
.size spark_riemann, .Lend_spark_riemann-spark_riemann

.section .rodata
.align 8
.LC_half:
    .quad 0x3FE0000000000000   /* 0.5 */
