.att_syntax prefix

/* component offsets for 7-variable state arrays */
.equ COMP_RHO, 0
.equ COMP_U, 8
.equ COMP_V, 16
.equ COMP_W, 24
.equ COMP_P, 32
.equ COMP_GAMMA, 40
.equ COMP_RE, 48

.equ SLOT, 0
.macro NEWSLOT name
    .equ \name, -(SLOT+8)
    .equ SLOT, (SLOT+8)
.endm
.macro NEWARR name, cnt
    .equ \name, -(SLOT+8*\cnt)
    .equ SLOT, (SLOT+8*\cnt)
.endm

NEWSLOT V_M
NEWSLOT V_B1
NEWSLOT V_B2
NEWSLOT V_B3
NEWSLOT V_TAU
NEWSLOT V_C1
NEWSLOT V_C2
NEWSLOT V_C3
NEWSLOT V_RVAL
NEWSLOT V_LVAL

NEWARR LARR,7
NEWARR RARR,7
NEWARR ULARR,5
NEWARR URARR,5
NEWARR FLARR,5
NEWARR FRARR,5
NEWARR FOUTARR,5
NEWARR USARR,5
NEWARR AARR,7
NEWARR BARR,7
NEWARR CAARR,5
NEWARR CBARR,5

NEWSLOT V_CL
NEWSLOT V_CR
NEWSLOT V_SL
NEWSLOT V_SR
NEWSLOT V_EL
NEWSLOT V_ER
NEWSLOT V_QS
NEWSLOT V_PS
NEWSLOT V_SSEL
NEWSLOT V_DSEL
NEWSLOT V_TMPA
NEWSLOT V_TMPB
NEWSLOT V_NU

.equ FIXED_SIZE, SLOT
.equ FIXED_SIZE_ALIGNED, ((FIXED_SIZE+15)/16)*16

/* dst xmm = q[(cellreg+extra+4)*7 + comp] */
.macro LOADQ dst, cellreg, extra, comp
    lea (\extra+4)(\cellreg), %rax
    imul $56, %rax
    add %r13, %rax
    movsd (\comp*8)(%rax), \dst
.endm

/* dst xmm = q[(cellreg+extra+4)*7 + compreg] */
.macro LOADQK dst, cellreg, extra, compreg
    lea (\extra+4)(\cellreg), %rax
    imul $56, %rax
    add %r13, %rax
    lea (%rax,\compreg,8), %rax
    movsd (%rax), \dst
.endm

/* dst (gp reg) = baseptrreg + (cellreg+1)*56 + compreg*8 */
.macro RLADDR dst, cellreg, baseptrreg, compreg
    lea 1(\cellreg), \dst
    imul $56, \dst
    add \baseptrreg, \dst
    lea (\dst,\compreg,8), \dst
.endm

/* dst = baseptrreg + idxreg*56 */
.macro IDXBASE dst, idxreg, baseptrreg
    mov \idxreg, \dst
    imul $56, \dst
    add \baseptrreg, \dst
.endm

.macro CHECKTINY slot, flagreg
    movsd \slot(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jbe 80f
    ucomisd %xmm13, %xmm0
    jae 80f
    mov $1, \flagreg
80:
.endm

.section .rodata
.align 16
absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.align 8
one_const:  .double 1.0
tiny99:     .double 1e-99
c085:       .double 0.85
c10inv:     .double 10.0
c075:       .double 0.75
c05inv:     .double 2.0
c13_12:     .double 1.0833333333333333
c1_4:       .double 0.25
c2:         .double 2.0
c3:         .double 3.0
c4:         .double 4.0
c5:         .double 5.0
c7:         .double 7.0
c11:        .double 11.0
c1_6:       .double 0.16666666666666666
ceps:       .double 1e-36
k_da:       .double 0.1
k_db:       .double 0.6
k_dc:       .double 0.3
half:       .double 0.5

.text
.globl spark_faceflux
.type spark_faceflux, @function
spark_faceflux:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    mov %rsp, %rbp
    sub $FIXED_SIZE_ALIGNED, %rsp

    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %rbx
    mov %r8, %r15
    movsd %xmm0, %xmm13
    movsd %xmm1, %xmm14
    movsd %xmm2, %xmm15
    movsd %xmm3, %xmm12

    lea 2(%r12), %rax
    imul $56, %rax
    mov %rax, %rdx
    add %rax, %rax
    add $15, %rax
    and $-16, %rax
    sub %rax, %rsp
    mov %rsp, %r8
    lea (%rsp,%rdx,1), %r9

    /* ============ combined loop: flattening + WENO reconstruction ============ */
    mov $-1, %rdi
.Lcombined_loop:
    cmp %r12, %rdi
    jg .Lcombined_done

    movsd one_const(%rip), %xmm10
    .irp dj,-1,0,1
        lea \dj(%rdi), %rsi

        LOADQ %xmm0, %rsi, 1, 4
        LOADQ %xmm1, %rsi, -1, 4
        subsd %xmm1, %xmm0
        andpd absmask(%rip), %xmm0

        LOADQ %xmm2, %rsi, 2, 4
        LOADQ %xmm3, %rsi, -2, 4
        subsd %xmm3, %xmm2
        andpd absmask(%rip), %xmm2

        movsd tiny99(%rip), %xmm4
        maxsd %xmm2, %xmm4
        movsd %xmm0, %xmm5
        divsd %xmm4, %xmm5

        LOADQ %xmm6, %rsi, 0, 5
        LOADQ %xmm7, %rsi, 0, 4
        mulsd %xmm7, %xmm6
        movsd %xmm0, %xmm8
        divsd %xmm6, %xmm8

        movsd c085(%rip), %xmm9
        subsd %xmm5, %xmm9
        mulsd c10inv(%rip), %xmm9
        xorpd %xmm5, %xmm5
        maxsd %xmm5, %xmm9
        movsd one_const(%rip), %xmm5
        minsd %xmm5, %xmm9

        LOADQ %xmm0, %rsi, 1, 1
        LOADQ %xmm1, %rsi, -1, 1
        ucomisd %xmm1, %xmm0
        jb 90f
        movsd one_const(%rip), %xmm9
        jmp 91f
90:
        movsd c075(%rip), %xmm2
        subsd %xmm8, %xmm2
        mulsd c05inv(%rip), %xmm2
        xorpd %xmm3, %xmm3
        maxsd %xmm3, %xmm2
        movsd one_const(%rip), %xmm3
        minsd %xmm3, %xmm2
        maxsd %xmm2, %xmm9
91:
        minsd %xmm9, %xmm10
    .endr
    movsd %xmm10, V_M(%rbp)

    mov $0, %rsi
.Lk_loop:
    cmp $6, %rsi
    jg .Lk_done

    LOADQK %xmm0, %rdi, -2, %rsi
    LOADQK %xmm1, %rdi, -1, %rsi
    LOADQK %xmm2, %rdi, 0, %rsi
    LOADQK %xmm3, %rdi, 1, %rsi
    LOADQK %xmm4, %rdi, 2, %rsi

    movsd %xmm1, %xmm5
    addsd %xmm5, %xmm5
    movsd %xmm0, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm2, %xmm6
    mulsd %xmm6, %xmm6
    mulsd c13_12(%rip), %xmm6
    movsd %xmm1, %xmm5
    mulsd c4(%rip), %xmm5
    movsd %xmm0, %xmm7
    subsd %xmm5, %xmm7
    movsd %xmm2, %xmm5
    mulsd c3(%rip), %xmm5
    addsd %xmm5, %xmm7
    mulsd %xmm7, %xmm7
    mulsd c1_4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, V_B1(%rbp)

    movsd %xmm2, %xmm5
    addsd %xmm5, %xmm5
    movsd %xmm1, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd c13_12(%rip), %xmm6
    movsd %xmm1, %xmm7
    subsd %xmm3, %xmm7
    mulsd %xmm7, %xmm7
    mulsd c1_4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, V_B2(%rbp)

    movsd %xmm3, %xmm5
    addsd %xmm5, %xmm5
    movsd %xmm2, %xmm6
    subsd %xmm5, %xmm6
    addsd %xmm4, %xmm6
    mulsd %xmm6, %xmm6
    mulsd c13_12(%rip), %xmm6
    movsd %xmm2, %xmm7
    mulsd c3(%rip), %xmm7
    movsd %xmm3, %xmm5
    mulsd c4(%rip), %xmm5
    subsd %xmm5, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    mulsd c1_4(%rip), %xmm7
    addsd %xmm7, %xmm6
    movsd %xmm6, V_B3(%rbp)

    movsd V_B1(%rbp), %xmm5
    subsd %xmm6, %xmm5
    andpd absmask(%rip), %xmm5
    movsd %xmm5, V_TAU(%rbp)

    movsd V_B1(%rbp), %xmm5
    addsd ceps(%rip), %xmm5
    movsd V_TAU(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd one_const(%rip), %xmm6
    movsd %xmm6, V_C1(%rbp)

    movsd V_B2(%rbp), %xmm5
    addsd ceps(%rip), %xmm5
    movsd V_TAU(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd one_const(%rip), %xmm6
    movsd %xmm6, V_C2(%rbp)

    movsd V_B3(%rbp), %xmm5
    addsd ceps(%rip), %xmm5
    movsd V_TAU(%rbp), %xmm6
    divsd %xmm5, %xmm6
    addsd one_const(%rip), %xmm6
    movsd %xmm6, V_C3(%rbp)

    movsd V_C1(%rbp), %xmm5
    mulsd k_da(%rip), %xmm5
    movsd V_C2(%rbp), %xmm6
    mulsd k_db(%rip), %xmm6
    movsd V_C3(%rbp), %xmm7
    mulsd k_dc(%rip), %xmm7
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8

    movsd %xmm0, %xmm9
    mulsd c2(%rip), %xmm9
    movsd %xmm1, %xmm10
    mulsd c7(%rip), %xmm10
    subsd %xmm10, %xmm9
    movsd %xmm2, %xmm10
    mulsd c11(%rip), %xmm10
    addsd %xmm10, %xmm9
    mulsd c1_6(%rip), %xmm9
    mulsd %xmm5, %xmm9
    movsd %xmm9, %xmm11

    movsd %xmm2, %xmm9
    mulsd c5(%rip), %xmm9
    movsd %xmm3, %xmm10
    mulsd c2(%rip), %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm1, %xmm10
    subsd %xmm10, %xmm9
    mulsd c1_6(%rip), %xmm9
    mulsd %xmm6, %xmm9
    addsd %xmm9, %xmm11

    movsd %xmm2, %xmm9
    mulsd c2(%rip), %xmm9
    movsd %xmm3, %xmm10
    mulsd c5(%rip), %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm4, %xmm10
    subsd %xmm10, %xmm9
    mulsd c1_6(%rip), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm11

    movsd %xmm11, %xmm9
    divsd %xmm8, %xmm9
    movsd %xmm9, V_RVAL(%rbp)

    movsd V_C1(%rbp), %xmm5
    mulsd k_dc(%rip), %xmm5
    movsd V_C2(%rbp), %xmm6
    mulsd k_db(%rip), %xmm6
    movsd V_C3(%rbp), %xmm7
    mulsd k_da(%rip), %xmm7
    movsd %xmm5, %xmm8
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm8

    movsd %xmm1, %xmm9
    mulsd c5(%rip), %xmm9
    movsd %xmm2, %xmm10
    mulsd c2(%rip), %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm0, %xmm10
    subsd %xmm10, %xmm9
    mulsd c1_6(%rip), %xmm9
    mulsd %xmm5, %xmm9
    movsd %xmm9, %xmm11

    movsd %xmm1, %xmm9
    mulsd c2(%rip), %xmm9
    movsd %xmm2, %xmm10
    mulsd c5(%rip), %xmm10
    addsd %xmm10, %xmm9
    movsd %xmm3, %xmm10
    subsd %xmm10, %xmm9
    mulsd c1_6(%rip), %xmm9
    mulsd %xmm6, %xmm9
    addsd %xmm9, %xmm11

    movsd %xmm2, %xmm9
    mulsd c11(%rip), %xmm9
    movsd %xmm3, %xmm10
    mulsd c7(%rip), %xmm10
    subsd %xmm10, %xmm9
    movsd %xmm4, %xmm10
    mulsd c2(%rip), %xmm10
    addsd %xmm10, %xmm9
    mulsd c1_6(%rip), %xmm9
    mulsd %xmm7, %xmm9
    addsd %xmm9, %xmm11

    movsd %xmm11, %xmm9
    divsd %xmm8, %xmm9
    movsd %xmm9, V_LVAL(%rbp)

    movsd V_RVAL(%rbp), %xmm9
    subsd %xmm2, %xmm9
    movsd V_M(%rbp), %xmm10
    mulsd %xmm10, %xmm9
    addsd %xmm2, %xmm9
    movsd %xmm9, V_RVAL(%rbp)

    movsd V_LVAL(%rbp), %xmm9
    subsd %xmm2, %xmm9
    mulsd %xmm10, %xmm9
    addsd %xmm2, %xmm9
    movsd %xmm9, V_LVAL(%rbp)

    movsd V_RVAL(%rbp), %xmm9
    subsd %xmm2, %xmm9
    movsd %xmm2, %xmm10
    movsd V_LVAL(%rbp), %xmm11
    subsd %xmm11, %xmm10
    mulsd %xmm10, %xmm9
    xorpd %xmm10, %xmm10
    ucomisd %xmm10, %xmm9
    ja .Lmono_skip
    movsd %xmm2, %xmm0
    movsd %xmm0, V_RVAL(%rbp)
    movsd %xmm0, V_LVAL(%rbp)
.Lmono_skip:

    RLADDR %rax, %rdi, %r8, %rsi
    movsd V_RVAL(%rbp), %xmm0
    movsd %xmm0, (%rax)
    RLADDR %rax, %rdi, %r9, %rsi
    movsd V_LVAL(%rbp), %xmm0
    movsd %xmm0, (%rax)

    inc %rsi
    jmp .Lk_loop
.Lk_done:

    mov $0, %rsi
    RLADDR %rax, %rdi, %r8, %rsi
    movsd (%rax), %xmm0
    maxsd %xmm14, %xmm0
    movsd %xmm0, (%rax)
    RLADDR %rax, %rdi, %r9, %rsi
    movsd (%rax), %xmm0
    maxsd %xmm14, %xmm0
    movsd %xmm0, (%rax)

    mov $4, %rsi
    RLADDR %rax, %rdi, %r8, %rsi
    movsd (%rax), %xmm0
    maxsd %xmm15, %xmm0
    movsd %xmm0, (%rax)
    RLADDR %rax, %rdi, %r9, %rsi
    movsd (%rax), %xmm0
    maxsd %xmm15, %xmm0
    movsd %xmm0, (%rax)

    inc %rdi
    jmp .Lcombined_loop
.Lcombined_done:

    /* ============ face loop: Riemann solver + viscosity ============ */
    mov $0, %rdi
.Lface_loop:
    cmp %r12, %rdi
    jg .Lface_done

    IDXBASE %rcx, %rdi, %r8
    mov $0, %rax
.LloadL:
    cmp $7, %rax
    jge .LloadL_done
    movsd (%rcx,%rax,8), %xmm0
    movsd %xmm0, LARR(%rbp,%rax,8)
    inc %rax
    jmp .LloadL
.LloadL_done:

    lea 1(%rdi), %r11
    IDXBASE %rcx, %r11, %r9
    mov $0, %rax
.LloadR:
    cmp $7, %rax
    jge .LloadR_done
    movsd (%rcx,%rax,8), %xmm0
    movsd %xmm0, RARR(%rbp,%rax,8)
    inc %rax
    jmp .LloadR
.LloadR_done:

    mov $0, %r10
    CHECKTINY (LARR+COMP_RHO), %r10
    CHECKTINY (RARR+COMP_RHO), %r10
    CHECKTINY (LARR+COMP_P), %r10
    CHECKTINY (RARR+COMP_P), %r10
    test %r10, %r10
    jnz .Lzero_flux

    movsd (LARR+COMP_GAMMA)(%rbp), %xmm0
    mulsd (LARR+COMP_P)(%rbp), %xmm0
    divsd (LARR+COMP_RHO)(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, V_CL(%rbp)

    movsd (RARR+COMP_GAMMA)(%rbp), %xmm0
    mulsd (RARR+COMP_P)(%rbp), %xmm0
    divsd (RARR+COMP_RHO)(%rbp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, V_CR(%rbp)

    movsd (LARR+COMP_U)(%rbp), %xmm0
    subsd V_CL(%rbp), %xmm0
    movsd (RARR+COMP_U)(%rbp), %xmm1
    subsd V_CR(%rbp), %xmm1
    minsd %xmm1, %xmm0
    movsd %xmm0, V_SL(%rbp)

    movsd (LARR+COMP_U)(%rbp), %xmm0
    addsd V_CL(%rbp), %xmm0
    movsd (RARR+COMP_U)(%rbp), %xmm1
    addsd V_CR(%rbp), %xmm1
    maxsd %xmm1, %xmm0
    movsd %xmm0, V_SR(%rbp)

    movsd (LARR+COMP_U)(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd (LARR+COMP_V)(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd (LARR+COMP_W)(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd (LARR+COMP_RHO)(%rbp), %xmm0
    mulsd half(%rip), %xmm0
    addsd (LARR+COMP_RE)(%rbp), %xmm0
    movsd %xmm0, V_EL(%rbp)

    movsd (RARR+COMP_U)(%rbp), %xmm0
    mulsd %xmm0, %xmm0
    movsd (RARR+COMP_V)(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    movsd (RARR+COMP_W)(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    mulsd (RARR+COMP_RHO)(%rbp), %xmm0
    mulsd half(%rip), %xmm0
    addsd (RARR+COMP_RE)(%rbp), %xmm0
    movsd %xmm0, V_ER(%rbp)

    movsd (LARR+COMP_RHO)(%rbp), %xmm0
    movsd %xmm0, ULARR(%rbp)
    movsd (LARR+COMP_U)(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (ULARR+8)(%rbp)
    movsd (LARR+COMP_V)(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (ULARR+16)(%rbp)
    movsd (LARR+COMP_W)(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (ULARR+24)(%rbp)
    movsd V_EL(%rbp), %xmm1
    movsd %xmm1, (ULARR+32)(%rbp)

    movsd (RARR+COMP_RHO)(%rbp), %xmm0
    movsd %xmm0, URARR(%rbp)
    movsd (RARR+COMP_U)(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (URARR+8)(%rbp)
    movsd (RARR+COMP_V)(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (URARR+16)(%rbp)
    movsd (RARR+COMP_W)(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (URARR+24)(%rbp)
    movsd V_ER(%rbp), %xmm1
    movsd %xmm1, (URARR+32)(%rbp)

    movsd (ULARR+8)(%rbp), %xmm0
    movsd %xmm0, FLARR(%rbp)
    movsd (LARR+COMP_U)(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    addsd (LARR+COMP_P)(%rbp), %xmm1
    movsd %xmm1, (FLARR+8)(%rbp)
    movsd (LARR+COMP_V)(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (FLARR+16)(%rbp)
    movsd (LARR+COMP_W)(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (FLARR+24)(%rbp)
    movsd V_EL(%rbp), %xmm1
    addsd (LARR+COMP_P)(%rbp), %xmm1
    mulsd (LARR+COMP_U)(%rbp), %xmm1
    movsd %xmm1, (FLARR+32)(%rbp)

    movsd (URARR+8)(%rbp), %xmm0
    movsd %xmm0, FRARR(%rbp)
    movsd (RARR+COMP_U)(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    addsd (RARR+COMP_P)(%rbp), %xmm1
    movsd %xmm1, (FRARR+8)(%rbp)
    movsd (RARR+COMP_V)(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (FRARR+16)(%rbp)
    movsd (RARR+COMP_W)(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (FRARR+24)(%rbp)
    movsd V_ER(%rbp), %xmm1
    addsd (RARR+COMP_P)(%rbp), %xmm1
    mulsd (RARR+COMP_U)(%rbp), %xmm1
    movsd %xmm1, (FRARR+32)(%rbp)

    test %rbx, %rbx
    jz .Lstep3_normal
    mov (%r14,%rdi,8), %rax
    or 8(%r14,%rdi,8), %rax
    jz .Lstep3_normal

    movsd V_SL(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja .Lcopy_FL
    movsd V_SR(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jb .Lcopy_FR

    movsd V_SR(%rbp), %xmm8
    movsd V_SL(%rbp), %xmm9
    movsd %xmm8, %xmm10
    subsd %xmm9, %xmm10
    movsd %xmm8, %xmm11
    mulsd %xmm9, %xmm11
    mov $0, %rax
.Lhll_loop:
    cmp $5, %rax
    jge .Lflux_store_done
    movsd FLARR(%rbp,%rax,8), %xmm0
    mulsd %xmm8, %xmm0
    movsd FRARR(%rbp,%rax,8), %xmm1
    mulsd %xmm9, %xmm1
    subsd %xmm1, %xmm0
    movsd URARR(%rbp,%rax,8), %xmm2
    subsd ULARR(%rbp,%rax,8), %xmm2
    mulsd %xmm11, %xmm2
    addsd %xmm2, %xmm0
    divsd %xmm10, %xmm0
    movsd %xmm0, FOUTARR(%rbp,%rax,8)
    inc %rax
    jmp .Lhll_loop

.Lstep3_normal:
    movsd V_SL(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae .Lcopy_FL

    movsd V_SR(%rbp), %xmm0
    subsd (RARR+COMP_U)(%rbp), %xmm0
    movsd %xmm0, V_TMPA(%rbp)
    movsd V_SL(%rbp), %xmm1
    subsd (LARR+COMP_U)(%rbp), %xmm1
    movsd %xmm1, V_TMPB(%rbp)

    movsd (RARR+COMP_RHO)(%rbp), %xmm0
    mulsd (RARR+COMP_U)(%rbp), %xmm0
    mulsd V_TMPA(%rbp), %xmm0
    movsd (LARR+COMP_RHO)(%rbp), %xmm1
    mulsd (LARR+COMP_U)(%rbp), %xmm1
    mulsd V_TMPB(%rbp), %xmm1
    subsd %xmm1, %xmm0
    addsd (LARR+COMP_P)(%rbp), %xmm0
    movsd (RARR+COMP_P)(%rbp), %xmm1
    subsd %xmm1, %xmm0

    movsd (RARR+COMP_RHO)(%rbp), %xmm1
    mulsd V_TMPA(%rbp), %xmm1
    movsd (LARR+COMP_RHO)(%rbp), %xmm2
    mulsd V_TMPB(%rbp), %xmm2
    subsd %xmm2, %xmm1

    divsd %xmm1, %xmm0
    movsd %xmm0, V_QS(%rbp)

    movsd V_QS(%rbp), %xmm0
    subsd (LARR+COMP_U)(%rbp), %xmm0
    mulsd V_TMPB(%rbp), %xmm0
    mulsd (LARR+COMP_RHO)(%rbp), %xmm0
    addsd (LARR+COMP_P)(%rbp), %xmm0
    movsd %xmm0, V_PS(%rbp)

    movsd V_QS(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae .LuseL
    movsd V_SR(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae .LuseR
    jmp .Lcopy_FR

.LuseL:
    movsd V_SL(%rbp), %xmm0
    movsd %xmm0, V_SSEL(%rbp)
    subsd V_QS(%rbp), %xmm0
    movsd %xmm0, V_DSEL(%rbp)
    movsd V_SSEL(%rbp), %xmm0
    subsd (LARR+COMP_U)(%rbp), %xmm0
    movsd %xmm0, V_TMPA(%rbp)
    movsd (LARR+COMP_RHO)(%rbp), %xmm0
    mulsd V_TMPA(%rbp), %xmm0
    divsd V_DSEL(%rbp), %xmm0
    movsd %xmm0, USARR(%rbp)
    movsd %xmm0, %xmm1
    mulsd V_QS(%rbp), %xmm1
    movsd %xmm1, (USARR+8)(%rbp)
    movsd %xmm0, %xmm1
    mulsd (LARR+COMP_V)(%rbp), %xmm1
    movsd %xmm1, (USARR+16)(%rbp)
    movsd %xmm0, %xmm1
    mulsd (LARR+COMP_W)(%rbp), %xmm1
    movsd %xmm1, (USARR+24)(%rbp)
    movsd V_EL(%rbp), %xmm1
    mulsd V_TMPA(%rbp), %xmm1
    divsd V_DSEL(%rbp), %xmm1
    movsd V_PS(%rbp), %xmm2
    mulsd V_QS(%rbp), %xmm2
    movsd (LARR+COMP_P)(%rbp), %xmm3
    mulsd (LARR+COMP_U)(%rbp), %xmm3
    subsd %xmm3, %xmm2
    divsd V_DSEL(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (USARR+32)(%rbp)

    mov $0, %rax
.LstarL_loop:
    cmp $5, %rax
    jge .Lflux_store_done
    movsd USARR(%rbp,%rax,8), %xmm0
    subsd ULARR(%rbp,%rax,8), %xmm0
    mulsd V_SSEL(%rbp), %xmm0
    addsd FLARR(%rbp,%rax,8), %xmm0
    movsd %xmm0, FOUTARR(%rbp,%rax,8)
    inc %rax
    jmp .LstarL_loop

.LuseR:
    movsd V_SR(%rbp), %xmm0
    movsd %xmm0, V_SSEL(%rbp)
    subsd V_QS(%rbp), %xmm0
    movsd %xmm0, V_DSEL(%rbp)
    movsd V_SSEL(%rbp), %xmm0
    subsd (RARR+COMP_U)(%rbp), %xmm0
    movsd %xmm0, V_TMPA(%rbp)
    movsd (RARR+COMP_RHO)(%rbp), %xmm0
    mulsd V_TMPA(%rbp), %xmm0
    divsd V_DSEL(%rbp), %xmm0
    movsd %xmm0, USARR(%rbp)
    movsd %xmm0, %xmm1
    mulsd V_QS(%rbp), %xmm1
    movsd %xmm1, (USARR+8)(%rbp)
    movsd %xmm0, %xmm1
    mulsd (RARR+COMP_V)(%rbp), %xmm1
    movsd %xmm1, (USARR+16)(%rbp)
    movsd %xmm0, %xmm1
    mulsd (RARR+COMP_W)(%rbp), %xmm1
    movsd %xmm1, (USARR+24)(%rbp)
    movsd V_ER(%rbp), %xmm1
    mulsd V_TMPA(%rbp), %xmm1
    divsd V_DSEL(%rbp), %xmm1
    movsd V_PS(%rbp), %xmm2
    mulsd V_QS(%rbp), %xmm2
    movsd (RARR+COMP_P)(%rbp), %xmm3
    mulsd (RARR+COMP_U)(%rbp), %xmm3
    subsd %xmm3, %xmm2
    divsd V_DSEL(%rbp), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (USARR+32)(%rbp)

    mov $0, %rax
.LstarR_loop:
    cmp $5, %rax
    jge .Lflux_store_done
    movsd USARR(%rbp,%rax,8), %xmm0
    subsd URARR(%rbp,%rax,8), %xmm0
    mulsd V_SSEL(%rbp), %xmm0
    addsd FRARR(%rbp,%rax,8), %xmm0
    movsd %xmm0, FOUTARR(%rbp,%rax,8)
    inc %rax
    jmp .LstarR_loop

.Lcopy_FL:
    mov $0, %rax
.Lcopy_FL_loop:
    cmp $5, %rax
    jge .Lflux_store_done
    movsd FLARR(%rbp,%rax,8), %xmm0
    movsd %xmm0, FOUTARR(%rbp,%rax,8)
    inc %rax
    jmp .Lcopy_FL_loop

.Lcopy_FR:
    mov $0, %rax
.Lcopy_FR_loop:
    cmp $5, %rax
    jge .Lflux_store_done
    movsd FRARR(%rbp,%rax,8), %xmm0
    movsd %xmm0, FOUTARR(%rbp,%rax,8)
    inc %rax
    jmp .Lcopy_FR_loop

.Lzero_flux:
    xorpd %xmm0, %xmm0
    movsd %xmm0, FOUTARR(%rbp)
    movsd %xmm0, (FOUTARR+8)(%rbp)
    movsd %xmm0, (FOUTARR+16)(%rbp)
    movsd %xmm0, (FOUTARR+24)(%rbp)
    movsd %xmm0, (FOUTARR+32)(%rbp)

.Lflux_store_done:
    lea 3(%rdi), %rcx
    imul $56, %rcx
    add %r13, %rcx
    mov $0, %rax
.LloadA_loop:
    cmp $7, %rax
    jge .LloadA_done
    movsd (%rcx,%rax,8), %xmm0
    movsd %xmm0, AARR(%rbp,%rax,8)
    inc %rax
    jmp .LloadA_loop
.LloadA_done:

    lea 4(%rdi), %rcx
    imul $56, %rcx
    add %r13, %rcx
    mov $0, %rax
.LloadB_loop:
    cmp $7, %rax
    jge .LloadB_done
    movsd (%rcx,%rax,8), %xmm0
    movsd %xmm0, BARR(%rbp,%rax,8)
    inc %rax
    jmp .LloadB_loop
.LloadB_done:

    movsd (AARR+COMP_U)(%rbp), %xmm0
    subsd (BARR+COMP_U)(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    maxsd %xmm1, %xmm0
    mulsd %xmm12, %xmm0
    movsd %xmm0, V_NU(%rbp)

    movsd (AARR+COMP_RHO)(%rbp), %xmm0
    movsd %xmm0, CAARR(%rbp)
    movsd (AARR+COMP_U)(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (CAARR+8)(%rbp)
    movsd (AARR+COMP_V)(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (CAARR+16)(%rbp)
    movsd (AARR+COMP_W)(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (CAARR+24)(%rbp)
    movsd (AARR+COMP_U)(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    movsd (AARR+COMP_V)(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd (AARR+COMP_W)(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd half(%rip), %xmm1
    addsd (AARR+COMP_RE)(%rbp), %xmm1
    movsd %xmm1, (CAARR+32)(%rbp)

    movsd (BARR+COMP_RHO)(%rbp), %xmm0
    movsd %xmm0, CBARR(%rbp)
    movsd (BARR+COMP_U)(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (CBARR+8)(%rbp)
    movsd (BARR+COMP_V)(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (CBARR+16)(%rbp)
    movsd (BARR+COMP_W)(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (CBARR+24)(%rbp)
    movsd (BARR+COMP_U)(%rbp), %xmm1
    mulsd %xmm1, %xmm1
    movsd (BARR+COMP_V)(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    movsd (BARR+COMP_W)(%rbp), %xmm2
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    mulsd half(%rip), %xmm1
    addsd (BARR+COMP_RE)(%rbp), %xmm1
    movsd %xmm1, (CBARR+32)(%rbp)

    imul $40, %rdi, %rax
    add %r15, %rax
    mov $0, %rcx
.Lvisc_loop:
    cmp $5, %rcx
    jge .Lvisc_done
    movsd CAARR(%rbp,%rcx,8), %xmm0
    subsd CBARR(%rbp,%rcx,8), %xmm0
    mulsd V_NU(%rbp), %xmm0
    addsd FOUTARR(%rbp,%rcx,8), %xmm0
    movsd %xmm0, (%rax,%rcx,8)
    inc %rcx
    jmp .Lvisc_loop
.Lvisc_done:

    inc %rdi
    jmp .Lface_loop
.Lface_done:

    mov %rbp, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.size spark_faceflux, .-spark_faceflux
