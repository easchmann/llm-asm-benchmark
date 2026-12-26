/* ni_faceflux - x86-64 SysV AT&T GNU as implementation */
.text
.globl ni_faceflux
.type ni_faceflux,@function

#define DENS 0
#define VELX 1
#define VELY 2
#define VELZ 3
#define PRES 4
#define GAMC 5
#define RHOE 6

#define OFF_TINY       0
#define OFF_SMALLDENS  8
#define OFF_SMALLPRES  16
#define OFF_CVISC      24
#define OFF_PREVP      32
#define OFF_QM         (OFF_PREVP+56)
#define OFF_QP         (OFF_QM+56)
#define OFF_UL         (OFF_QP+56)
#define OFF_UR         (OFF_UL+40)
#define OFF_FL         (OFF_UR+40)
#define OFF_FR         (OFF_FL+40)
#define OFF_US         (OFF_FR+40)
#define OFF_UA         (OFF_US+40)
#define OFF_UB         (OFF_UA+40)
#define OFF_F          (OFF_UB+40)
#define OFF_C          (OFF_F+40)
#define OFF_N          (OFF_C+8)
#define OFF_SCRATCH    (OFF_N+8)
#define OFF_FVAL       (OFF_SCRATCH+8)
#define OFF_CP1        (OFF_FVAL+8)
#define OFF_CP2        (OFF_CP1+8)
#define OFF_CP3        (OFF_CP2+8)
#define OFF_CM1        (OFF_CP3+8)
#define OFF_CM2        (OFF_CM1+8)
#define OFF_CM3        (OFF_CM2+8)
#define OFF_LM         (OFF_CM3+8)
#define OFF_RM         (OFF_LM+8)
#define OFF_CONTACT    (OFF_RM+8)
#define OFF_PSTAR      (OFF_CONTACT+8)
#define OFF_SL         (OFF_PSTAR+8)
#define OFF_SR         (OFF_SL+8)
#define OFF_NU         (OFF_SR+8)
#define OFF_END        (OFF_NU+8)

/* Round frame size up to a safely large, 16-aligned value */
#define FRAME_SIZE 768

ni_faceflux:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    sub     $FRAME_SIZE, %rsp

    mov     %rdi, %rbx
    mov     %rsi, %r12
    mov     %rdx, %r13
    mov     %rcx, %r14
    mov     %r8,  %r15

    movsd   %xmm0, OFF_TINY(%rsp)
    movsd   %xmm1, OFF_SMALLDENS(%rsp)
    movsd   %xmm2, OFF_SMALLPRES(%rsp)
    movsd   %xmm3, OFF_CVISC(%rsp)
    mov     %rbx, OFF_N(%rsp)

    mov     $-1, %r9
    mov     %r9, OFF_C(%rsp)

.Lloop_c:
    mov     OFF_C(%rsp), %r9
    cmp     %rbx, %r9
    jg      .Ldone_loop

    /* &Q(c,0) */
    lea     3(%r9), %rax
    imul    $7, %rax, %rax
    lea     (%r12,%rax,8), %r11

    /* dp = |Q(i+1,PRES) - Q(i-1,PRES)| */
    movsd   56+8*PRES(%r11), %xmm0
    movsd   -56+8*PRES(%r11), %xmm1
    subsd   %xmm1, %xmm0
    xorpd   %xmm2, %xmm2
    movapd  %xmm0, %xmm3
    subsd   %xmm0, %xmm2
    maxsd   %xmm2, %xmm3
    movapd  %xmm3, %xmm4              /* dp */

    movsd   112+8*PRES(%r11), %xmm0
    movsd   -112+8*PRES(%r11), %xmm1
    subsd   %xmm1, %xmm0
    xorpd   %xmm2, %xmm2
    movapd  %xmm0, %xmm3
    subsd   %xmm0, %xmm2
    maxsd   %xmm2, %xmm3
    movapd  %xmm3, %xmm5              /* dp2 */

    movsd   .Lc_1e_99(%rip), %xmm6
    movapd  %xmm5, %xmm0
    maxsd   %xmm6, %xmm0
    movapd  %xmm4, %xmm1
    divsd   %xmm0, %xmm1              /* b */
    movapd  %xmm1, %xmm7

    movsd   8*GAMC(%r11), %xmm0
    mulsd   8*PRES(%r11), %xmm0
    movapd  %xmm4, %xmm1
    divsd   %xmm0, %xmm1              /* z */
    movapd  %xmm1, %xmm8

    movsd   .Lc_0_85(%rip), %xmm0
    subsd   %xmm7, %xmm0
    movsd   .Lc_0_10(%rip), %xmm1
    divsd   %xmm1, %xmm0
    movsd   .Lc_1_0(%rip), %xmm1
    minsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm9               /* a */

    movsd   .Lc_1_0(%rip), %xmm10

    movsd   56+8*VELX(%r11), %xmm0
    movsd   8*VELX(%r11), %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lflat_after
    movsd   .Lc_0_75(%rip), %xmm0
    subsd   %xmm8, %xmm0
    movsd   .Lc_0_50(%rip), %xmm2
    divsd   %xmm2, %xmm0
    movsd   .Lc_1_0(%rip), %xmm2
    minsd   %xmm2, %xmm0
    movapd  %xmm9, %xmm1
    maxsd   %xmm0, %xmm1
    movapd  %xmm1, %xmm10
.Lflat_after:
    movsd   .Lc_1_0(%rip), %xmm1
    minsd   %xmm1, %xmm10
    movsd   %xmm10, OFF_FVAL(%rsp)

    xor     %r8, %r8
.Lrecon_loop:
    cmp     $7, %r8
    jge     .Lrecon_done
    lea     (%r11,%r8,8), %rax
    movsd   -112(%rax), %xmm0
    movsd   -56(%rax), %xmm1
    movsd   (%rax), %xmm2
    movsd   56(%rax), %xmm3
    movsd   112(%rax), %xmm4

    movapd  %xmm0, %xmm5
    mulsd   .Lc_2(%rip), %xmm5
    movapd  %xmm1, %xmm6
    mulsd   .Lc_7(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .Lc_11(%rip), %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lc_6(%rip), %xmm5
    movsd   %xmm5, OFF_CP1(%rsp)

    movapd  %xmm1, %xmm5
    xorpd   .Lc_signmask(%rip), %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .Lc_5(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm3, %xmm6
    mulsd   .Lc_2(%rip), %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lc_6(%rip), %xmm5
    movsd   %xmm5, OFF_CP2(%rsp)

    movapd  %xmm2, %xmm5
    mulsd   .Lc_2(%rip), %xmm5
    movapd  %xmm3, %xmm6
    mulsd   .Lc_5(%rip), %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm4, %xmm5
    divsd   .Lc_6(%rip), %xmm5
    movsd   %xmm5, OFF_CP3(%rsp)

    movapd  %xmm0, %xmm5
    xorpd   .Lc_signmask(%rip), %xmm5
    movapd  %xmm1, %xmm6
    mulsd   .Lc_5(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .Lc_2(%rip), %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lc_6(%rip), %xmm5
    movsd   %xmm5, OFF_CM1(%rsp)

    movapd  %xmm1, %xmm5
    mulsd   .Lc_2(%rip), %xmm5
    movapd  %xmm2, %xmm6
    mulsd   .Lc_5(%rip), %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm3, %xmm5
    divsd   .Lc_6(%rip), %xmm5
    movsd   %xmm5, OFF_CM2(%rsp)

    movapd  %xmm2, %xmm5
    mulsd   .Lc_11(%rip), %xmm5
    movapd  %xmm3, %xmm6
    mulsd   .Lc_7(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movapd  %xmm4, %xmm6
    mulsd   .Lc_2(%rip), %xmm6
    addsd   %xmm6, %xmm5
    divsd   .Lc_6(%rip), %xmm5
    movsd   %xmm5, OFF_CM3(%rsp)

    /* b1 */
    movapd  %xmm0, %xmm5
    movapd  %xmm1, %xmm6
    mulsd   .Lc_2(%rip), %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5
    movapd  %xmm5, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc_13_12(%rip), %xmm6
    movapd  %xmm0, %xmm5
    movapd  %xmm1, %xmm12
    mulsd   .Lc_4(%rip), %xmm12
    subsd   %xmm12, %xmm5
    movapd  %xmm2, %xmm12
    mulsd   .Lc_3(%rip), %xmm12
    addsd   %xmm12, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .Lc_0_25(%rip), %xmm5
    addsd   %xmm5, %xmm6             /* b1 in xmm6 */
    movapd  %xmm6, %xmm13            /* b1 -> xmm13 */

    /* b2 */
    movapd  %xmm1, %xmm5
    movapd  %xmm2, %xmm12
    mulsd   .Lc_2(%rip), %xmm12
    subsd   %xmm12, %xmm5
    addsd   %xmm3, %xmm5
    movapd  %xmm5, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc_13_12(%rip), %xmm6
    movapd  %xmm1, %xmm5
    subsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .Lc_0_25(%rip), %xmm5
    addsd   %xmm5, %xmm6             /* b2 */
    movapd  %xmm6, %xmm14            /* b2 -> xmm14 */

    /* b3 */
    movapd  %xmm2, %xmm5
    movapd  %xmm3, %xmm12
    mulsd   .Lc_2(%rip), %xmm12
    subsd   %xmm12, %xmm5
    addsd   %xmm4, %xmm5
    movapd  %xmm5, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc_13_12(%rip), %xmm6
    movapd  %xmm2, %xmm5
    mulsd   .Lc_3(%rip), %xmm5
    movapd  %xmm3, %xmm12
    mulsd   .Lc_4(%rip), %xmm12
    subsd   %xmm12, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .Lc_0_25(%rip), %xmm5
    addsd   %xmm5, %xmm6             /* b3 */
    movapd  %xmm6, %xmm15            /* b3 -> xmm15 */

    /* tau = |b1-b3| */
    movapd  %xmm13, %xmm7
    subsd   %xmm15, %xmm7
    movapd  %xmm7, %xmm8
    xorpd   .Lc_signmask(%rip), %xmm8
    maxsd   %xmm8, %xmm7              /* tau in xmm7 */

    movsd   .Lc_1e_36(%rip), %xmm12
    movsd   .Lc_1_0(%rip), %xmm11

    movapd  %xmm13, %xmm9
    addsd   %xmm12, %xmm9
    movapd  %xmm7, %xmm10
    divsd   %xmm9, %xmm10
    addsd   %xmm11, %xmm10
    movapd  %xmm10, %xmm13            /* new b1 */

    movapd  %xmm14, %xmm9
    addsd   %xmm12, %xmm9
    movapd  %xmm7, %xmm10
    divsd   %xmm9, %xmm10
    addsd   %xmm11, %xmm10
    movapd  %xmm10, %xmm14            /* new b2 */

    movapd  %xmm15, %xmm9
    addsd   %xmm12, %xmm9
    movapd  %xmm7, %xmm10
    divsd   %xmm9, %xmm10
    addsd   %xmm11, %xmm10
    movapd  %xmm10, %xmm15            /* new b3 */

    /* up: w1=0.1*b1, w2=0.6*b2, w3=0.3*b3 */
    movapd  %xmm13, %xmm9
    mulsd   .Lc_0_1(%rip), %xmm9
    movapd  %xmm14, %xmm10
    mulsd   .Lc_0_6(%rip), %xmm10
    movapd  %xmm15, %xmm11
    mulsd   .Lc_0_3(%rip), %xmm11
    movapd  %xmm9, %xmm12
    addsd   %xmm10, %xmm12
    addsd   %xmm11, %xmm12             /* sum */

    movsd   OFF_CP1(%rsp), %xmm5
    movsd   OFF_CP2(%rsp), %xmm6
    movsd   OFF_CP3(%rsp), %xmm7

    movapd  %xmm9, %xmm8
    divsd   %xmm12, %xmm8
    mulsd   %xmm5, %xmm8
    movapd  %xmm10, %xmm0
    divsd   %xmm12, %xmm0
    mulsd   %xmm6, %xmm0
    addsd   %xmm0, %xmm8
    movapd  %xmm11, %xmm0
    divsd   %xmm12, %xmm0
    mulsd   %xmm7, %xmm0
    addsd   %xmm0, %xmm8                /* up */
    movsd   %xmm8, OFF_SCRATCH(%rsp)    /* up temp */

    /* um: w1=0.3*b1, w2=0.6*b2, w3=0.1*b3 */
    movapd  %xmm13, %xmm9
    mulsd   .Lc_0_3(%rip), %xmm9
    movapd  %xmm14, %xmm10
    mulsd   .Lc_0_6(%rip), %xmm10
    movapd  %xmm15, %xmm11
    mulsd   .Lc_0_1(%rip), %xmm11
    movapd  %xmm9, %xmm12
    addsd   %xmm10, %xmm12
    addsd   %xmm11, %xmm12

    movsd   OFF_CM1(%rsp), %xmm5
    movsd   OFF_CM2(%rsp), %xmm6
    movsd   OFF_CM3(%rsp), %xmm7

    movapd  %xmm9, %xmm8
    divsd   %xmm12, %xmm8
    mulsd   %xmm5, %xmm8
    movapd  %xmm10, %xmm0
    divsd   %xmm12, %xmm0
    mulsd   %xmm6, %xmm0
    addsd   %xmm0, %xmm8
    movapd  %xmm11, %xmm0
    divsd   %xmm12, %xmm0
    mulsd   %xmm7, %xmm0
    addsd   %xmm0, %xmm8                /* um in xmm8 */

    movsd   OFF_SCRATCH(%rsp), %xmm9    /* up */
    movsd   OFF_FVAL(%rsp), %xmm6       /* f */
    movsd   .Lc_1_0(%rip), %xmm1
    subsd   %xmm6, %xmm1                 /* 1-f */

    movapd  %xmm8, %xmm2
    mulsd   %xmm6, %xmm2
    movapd  %xmm1, %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm2                 /* um final */

    movapd  %xmm9, %xmm3
    mulsd   %xmm6, %xmm3
    movapd  %xmm1, %xmm4
    mulsd   (%rax), %xmm4
    addsd   %xmm4, %xmm3                 /* up final */

    movsd   (%rax), %xmm5
    movapd  %xmm3, %xmm0
    subsd   %xmm5, %xmm0
    movapd  %xmm5, %xmm1
    subsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm0
    xorpd   %xmm4, %xmm4
    comisd  %xmm4, %xmm0
    ja      .Lkeep
    movapd  %xmm5, %xmm2
    movapd  %xmm5, %xmm3
.Lkeep:
    movsd   %xmm2, OFF_QM(%rsp,%r8,8)
    movsd   %xmm3, OFF_QP(%rsp,%r8,8)

    inc     %r8
    jmp     .Lrecon_loop
.Lrecon_done:

    movsd   OFF_SMALLDENS(%rsp), %xmm0
    movsd   OFF_QM+8*DENS(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, OFF_QM+8*DENS(%rsp)
    movsd   OFF_SMALLPRES(%rsp), %xmm0
    movsd   OFF_QM+8*PRES(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, OFF_QM+8*PRES(%rsp)

    movsd   OFF_SMALLDENS(%rsp), %xmm0
    movsd   OFF_QP+8*DENS(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, OFF_QP+8*DENS(%rsp)
    movsd   OFF_SMALLPRES(%rsp), %xmm0
    movsd   OFF_QP+8*PRES(%rsp), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, OFF_QP+8*PRES(%rsp)

    mov     OFF_C(%rsp), %r9
    cmp     $0, %r9
    jl      .Lskip_face

    xor     %eax, %eax
    cmp     $0, %r14
    je      .Lhll_computed
    mov     (%r13,%r9,8), %rax
    test    %rax, %rax
    jnz     .Lhll_is1
    lea     1(%r9), %r10
    mov     (%r13,%r10,8), %rax
    test    %rax, %rax
    jz      .Lhll_is0
.Lhll_is1:
    mov     $1, %eax
    jmp     .Lhll_computed
.Lhll_is0:
    xor     %eax, %eax
.Lhll_computed:
    mov     %eax, %r10d

    lea     OFF_PREVP(%rsp), %rdi
    lea     OFF_QM(%rsp), %rsi

    movsd   8*DENS(%rdi), %xmm0
    movsd   8*DENS(%rsi), %xmm1
    minsd   %xmm1, %xmm0
    movsd   8*PRES(%rdi), %xmm1
    minsd   %xmm1, %xmm0
    movsd   8*PRES(%rsi), %xmm1
    minsd   %xmm1, %xmm0
    movsd   OFF_TINY(%rsp), %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lriemann_normal

    xorpd   %xmm0, %xmm0
    movsd   %xmm0, OFF_F+0(%rsp)
    movsd   %xmm0, OFF_F+8(%rsp)
    movsd   %xmm0, OFF_F+16(%rsp)
    movsd   %xmm0, OFF_F+24(%rsp)
    movsd   %xmm0, OFF_F+32(%rsp)
    jmp     .Lriemann_done

.Lriemann_normal:
    movsd   8*GAMC(%rdi), %xmm0
    mulsd   8*PRES(%rdi), %xmm0
    divsd   8*DENS(%rdi), %xmm0
    sqrtsd  %xmm0, %xmm0
    movsd   8*GAMC(%rsi), %xmm1
    mulsd   8*PRES(%rsi), %xmm1
    divsd   8*DENS(%rsi), %xmm1
    sqrtsd  %xmm1, %xmm1

    movsd   8*VELX(%rdi), %xmm2
    movsd   8*VELX(%rsi), %xmm3
    movapd  %xmm2, %xmm4
    subsd   %xmm0, %xmm4
    movapd  %xmm3, %xmm5
    subsd   %xmm1, %xmm5
    movapd  %xmm4, %xmm6
    minsd   %xmm5, %xmm6

    movapd  %xmm2, %xmm7
    addsd   %xmm0, %xmm7
    movapd  %xmm3, %xmm8
    addsd   %xmm1, %xmm8
    movapd  %xmm7, %xmm9
    maxsd   %xmm8, %xmm9

    movsd   %xmm6, OFF_SL(%rsp)
    movsd   %xmm9, OFF_SR(%rsp)

    /* cons(L) -> OFF_UL */
    movsd   8*DENS(%rdi), %xmm0
    movsd   %xmm0, OFF_UL(%rsp)
    movsd   8*VELX(%rdi), %xmm1
    movapd  %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, OFF_UL+8(%rsp)
    movsd   8*VELY(%rdi), %xmm3
    movapd  %xmm0, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, OFF_UL+16(%rsp)
    movsd   8*VELZ(%rdi), %xmm5
    movapd  %xmm0, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, OFF_UL+24(%rsp)
    movapd  %xmm1, %xmm7
    mulsd   %xmm1, %xmm7
    movapd  %xmm3, %xmm8
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm7
    movapd  %xmm5, %xmm8
    mulsd   %xmm5, %xmm8
    addsd   %xmm8, %xmm7
    mulsd   %xmm0, %xmm7
    mulsd   .Lc_0_5(%rip), %xmm7
    addsd   8*RHOE(%rdi), %xmm7
    movsd   %xmm7, OFF_UL+32(%rsp)

    /* cons(R) -> OFF_UR */
    movsd   8*DENS(%rsi), %xmm0
    movsd   %xmm0, OFF_UR(%rsp)
    movsd   8*VELX(%rsi), %xmm1
    movapd  %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, OFF_UR+8(%rsp)
    movsd   8*VELY(%rsi), %xmm3
    movapd  %xmm0, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, OFF_UR+16(%rsp)
    movsd   8*VELZ(%rsi), %xmm5
    movapd  %xmm0, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, OFF_UR+24(%rsp)
    movapd  %xmm1, %xmm7
    mulsd   %xmm1, %xmm7
    movapd  %xmm3, %xmm8
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm7
    movapd  %xmm5, %xmm8
    mulsd   %xmm5, %xmm8
    addsd   %xmm8, %xmm7
    mulsd   %xmm0, %xmm7
    mulsd   .Lc_0_5(%rip), %xmm7
    addsd   8*RHOE(%rsi), %xmm7
    movsd   %xmm7, OFF_UR+32(%rsp)

    /* phys(L,ul,fl) */
    movsd   8*VELX(%rdi), %xmm10
    movsd   OFF_UL(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, OFF_FL(%rsp)
    movsd   OFF_UL+8(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    addsd   8*PRES(%rdi), %xmm0
    movsd   %xmm0, OFF_FL+8(%rsp)
    movsd   OFF_UL+16(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, OFF_FL+16(%rsp)
    movsd   OFF_UL+24(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, OFF_FL+24(%rsp)
    movsd   OFF_UL+32(%rsp), %xmm0
    movsd   8*PRES(%rdi), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, OFF_FL+32(%rsp)

    /* phys(R,ur,fr) */
    movsd   8*VELX(%rsi), %xmm10
    movsd   OFF_UR(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, OFF_FR(%rsp)
    movsd   OFF_UR+8(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    addsd   8*PRES(%rsi), %xmm0
    movsd   %xmm0, OFF_FR+8(%rsp)
    movsd   OFF_UR+16(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, OFF_FR+16(%rsp)
    movsd   OFF_UR+24(%rsp), %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, OFF_FR+24(%rsp)
    movsd   OFF_UR+32(%rsp), %xmm0
    movsd   8*PRES(%rsi), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm10, %xmm0
    movsd   %xmm0, OFF_FR+32(%rsp)

    movsd   OFF_SL(%rsp), %xmm11
    movsd   OFF_SR(%rsp), %xmm12

    test    %r10d, %r10d
    jz      .Lriemann_exact

    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm11
    ja      .Lhll_left
    comisd  %xmm12, %xmm0
    ja      .Lhll_right
    movapd  %xmm12, %xmm13
    subsd   %xmm11, %xmm13
    mov     $0, %r9
.Lhll_mid_loop:
    cmp     $5, %r9
    jge     .Lriemann_done
    movsd   OFF_FL(%rsp,%r9,8), %xmm0
    mulsd   %xmm12, %xmm0
    movsd   OFF_FR(%rsp,%r9,8), %xmm1
    mulsd   %xmm11, %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm12, %xmm2
    mulsd   %xmm11, %xmm2
    movsd   OFF_UR(%rsp,%r9,8), %xmm3
    subsd   OFF_UL(%rsp,%r9,8), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    divsd   %xmm13, %xmm0
    movsd   %xmm0, OFF_F(%rsp,%r9,8)
    inc     %r9
    jmp     .Lhll_mid_loop

.Lhll_left:
    mov     $0, %r9
.Lhll_left_loop:
    cmp     $5, %r9
    jge     .Lriemann_done
    movsd   OFF_FL(%rsp,%r9,8), %xmm0
    movsd   %xmm0, OFF_F(%rsp,%r9,8)
    inc     %r9
    jmp     .Lhll_left_loop
.Lhll_right:
    mov     $0, %r9
.Lhll_right_loop:
    cmp     $5, %r9
    jge     .Lriemann_done
    movsd   OFF_FR(%rsp,%r9,8), %xmm0
    movsd   %xmm0, OFF_F(%rsp,%r9,8)
    inc     %r9
    jmp     .Lhll_right_loop

.Lriemann_exact:
    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm11
    jae     .Lexact_left
    comisd  %xmm12, %xmm0
    ja      .Lexact_right

    movsd   8*DENS(%rdi), %xmm0
    movapd  %xmm11, %xmm1
    subsd   8*VELX(%rdi), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, OFF_LM(%rsp)

    movsd   8*DENS(%rsi), %xmm1
    movapd  %xmm12, %xmm2
    subsd   8*VELX(%rsi), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, OFF_RM(%rsp)

    movsd   8*VELX(%rsi), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   8*VELX(%rdi), %xmm3
    mulsd   %xmm0, %xmm3
    subsd   %xmm3, %xmm2
    addsd   8*PRES(%rdi), %xmm2
    subsd   8*PRES(%rsi), %xmm2
    movapd  %xmm1, %xmm3
    subsd   %xmm0, %xmm3
    divsd   %xmm3, %xmm2
    movsd   %xmm2, OFF_CONTACT(%rsp)

    movapd  %xmm2, %xmm3
    subsd   8*VELX(%rdi), %xmm3
    mulsd   %xmm0, %xmm3
    addsd   8*PRES(%rdi), %xmm3
    movsd   %xmm3, OFF_PSTAR(%rsp)

    xorpd   %xmm4, %xmm4
    comisd  %xmm4, %xmm2
    jae     .Lcontact_pos

    movsd   8*VELX(%rsi), %xmm0
    movapd  %xmm12, %xmm1
    subsd   %xmm0, %xmm1
    movsd   OFF_CONTACT(%rsp), %xmm2
    movapd  %xmm12, %xmm3
    subsd   %xmm2, %xmm3

    movsd   8*DENS(%rsi), %xmm4
    mulsd   %xmm1, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, OFF_UA(%rsp)

    movsd   OFF_UR+16(%rsp), %xmm5
    mulsd   %xmm1, %xmm5
    divsd   %xmm3, %xmm5
    movsd   %xmm5, OFF_UA+16(%rsp)

    movsd   OFF_UR+24(%rsp), %xmm15
    mulsd   %xmm1, %xmm15
    divsd   %xmm3, %xmm15
    movsd   %xmm15, OFF_UA+24(%rsp)

    movapd  %xmm4, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, OFF_UA+8(%rsp)

    movsd   OFF_UR+32(%rsp), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   OFF_PSTAR(%rsp), %xmm8
    mulsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm0
    movsd   8*PRES(%rsi), %xmm9
    movsd   8*VELX(%rsi), %xmm10
    mulsd   %xmm10, %xmm9
    subsd   %xmm9, %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, OFF_UA+32(%rsp)

    mov     $0, %r9
.LstarR_loop:
    cmp     $5, %r9
    jge     .Lriemann_done
    movsd   OFF_UA(%rsp,%r9,8), %xmm0
    subsd   OFF_UR(%rsp,%r9,8), %xmm0
    mulsd   %xmm12, %xmm0
    addsd   OFF_FR(%rsp,%r9,8), %xmm0
    movsd   %xmm0, OFF_F(%rsp,%r9,8)
    inc     %r9
    jmp     .LstarR_loop

.Lcontact_pos:
    movsd   8*VELX(%rdi), %xmm0
    movapd  %xmm11, %xmm1
    subsd   %xmm0, %xmm1
    movsd   OFF_CONTACT(%rsp), %xmm2
    movapd  %xmm11, %xmm3
    subsd   %xmm2, %xmm3

    movsd   8*DENS(%rdi), %xmm4
    mulsd   %xmm1, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, OFF_UA(%rsp)

    movsd   OFF_UL+16(%rsp), %xmm5
    mulsd   %xmm1, %xmm5
    divsd   %xmm3, %xmm5
    movsd   %xmm5, OFF_UA+16(%rsp)

    movsd   OFF_UL+24(%rsp), %xmm15
    mulsd   %xmm1, %xmm15
    divsd   %xmm3, %xmm15
    movsd   %xmm15, OFF_UA+24(%rsp)

    movapd  %xmm4, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, OFF_UA+8(%rsp)

    movsd   OFF_UL+32(%rsp), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   OFF_PSTAR(%rsp), %xmm8
    mulsd   %xmm2, %xmm8
    addsd   %xmm8, %xmm0
    movsd   8*PRES(%rdi), %xmm9
    movsd   8*VELX(%rdi), %xmm10
    mulsd   %xmm10, %xmm9
    subsd   %xmm9, %xmm0
    divsd   %xmm3, %xmm0
    movsd   %xmm0, OFF_UA+32(%rsp)

    mov     $0, %r9
.Lstarl_loop:
    cmp     $5, %r9
    jge     .Lriemann_done
    movsd   OFF_UA(%rsp,%r9,8), %xmm0
    subsd   OFF_UL(%rsp,%r9,8), %xmm0
    mulsd   %xmm11, %xmm0
    addsd   OFF_FL(%rsp,%r9,8), %xmm0
    movsd   %xmm0, OFF_F(%rsp,%r9,8)
    inc     %r9
    jmp     .Lstarl_loop

.Lexact_left:
    mov     $0, %r9
.Lexact_left_loop:
    cmp     $5, %r9
    jge     .Lriemann_done
    movsd   OFF_FL(%rsp,%r9,8), %xmm0
    movsd   %xmm0, OFF_F(%rsp,%r9,8)
    inc     %r9
    jmp     .Lexact_left_loop
.Lexact_right:
    mov     $0, %r9
.Lexact_right_loop:
    cmp     $5, %r9
    jge     .Lriemann_done
    movsd   OFF_FR(%rsp,%r9,8), %xmm0
    movsd   %xmm0, OFF_F(%rsp,%r9,8)
    inc     %r9
    jmp     .Lexact_right_loop

.Lriemann_done:

    movsd   OFF_CVISC(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    comisd  %xmm1, %xmm0
    je      .Lno_visc

    mov     OFF_C(%rsp), %r9
    lea     2(%r9), %rax
    imul    $7, %rax, %rax
    lea     (%r12,%rax,8), %rdi
    lea     3(%r9), %rax
    imul    $7, %rax, %rax
    lea     (%r12,%rax,8), %rsi

    movsd   8*VELX(%rdi), %xmm2
    movsd   8*VELX(%rsi), %xmm3
    subsd   %xmm3, %xmm2
    xorpd   %xmm4, %xmm4
    maxsd   %xmm4, %xmm2
    mulsd   OFF_CVISC(%rsp), %xmm2
    movsd   %xmm2, OFF_NU(%rsp)

    /* cons(a) -> OFF_UA */
    movsd   8*DENS(%rdi), %xmm0
    movsd   %xmm0, OFF_UA(%rsp)
    movsd   8*VELX(%rdi), %xmm1
    movapd  %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, OFF_UA+8(%rsp)
    movsd   8*VELY(%rdi), %xmm3
    movapd  %xmm0, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, OFF_UA+16(%rsp)
    movsd   8*VELZ(%rdi), %xmm5
    movapd  %xmm0, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, OFF_UA+24(%rsp)
    movapd  %xmm1, %xmm7
    mulsd   %xmm1, %xmm7
    movapd  %xmm3, %xmm8
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm7
    movapd  %xmm5, %xmm8
    mulsd   %xmm5, %xmm8
    addsd   %xmm8, %xmm7
    mulsd   %xmm0, %xmm7
    mulsd   .Lc_0_5(%rip), %xmm7
    addsd   8*RHOE(%rdi), %xmm7
    movsd   %xmm7, OFF_UA+32(%rsp)

    /* cons(b) -> OFF_UB */
    movsd   8*DENS(%rsi), %xmm0
    movsd   %xmm0, OFF_UB(%rsp)
    movsd   8*VELX(%rsi), %xmm1
    movapd  %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, OFF_UB+8(%rsp)
    movsd   8*VELY(%rsi), %xmm3
    movapd  %xmm0, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, OFF_UB+16(%rsp)
    movsd   8*VELZ(%rsi), %xmm5
    movapd  %xmm0, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, OFF_UB+24(%rsp)
    movapd  %xmm1, %xmm7
    mulsd   %xmm1, %xmm7
    movapd  %xmm3, %xmm8
    mulsd   %xmm3, %xmm8
    addsd   %xmm8, %xmm7
    movapd  %xmm5, %xmm8
    mulsd   %xmm5, %xmm8
    addsd   %xmm8, %xmm7
    mulsd   %xmm0, %xmm7
    mulsd   .Lc_0_5(%rip), %xmm7
    addsd   8*RHOE(%rsi), %xmm7
    movsd   %xmm7, OFF_UB+32(%rsp)

    mov     $0, %r9
.Lvisc_loop:
    cmp     $5, %r9
    jge     .Lno_visc
    movsd   OFF_UA(%rsp,%r9,8), %xmm0
    subsd   OFF_UB(%rsp,%r9,8), %xmm0
    mulsd   OFF_NU(%rsp), %xmm0
    addsd   OFF_F(%rsp,%r9,8), %xmm0
    movsd   %xmm0, OFF_F(%rsp,%r9,8)
    inc     %r9
    jmp     .Lvisc_loop
.Lno_visc:

    mov     OFF_C(%rsp), %r9
    imul    $40, %r9, %rax
    add     %r15, %rax
    mov     $0, %r10
.Lstore_flux_loop:
    cmp     $5, %r10
    jge     .Lskip_face
    movsd   OFF_F(%rsp,%r10,8), %xmm0
    movsd   %xmm0, (%rax,%r10,8)
    inc     %r10
    jmp     .Lstore_flux_loop

.Lskip_face:

    mov     $0, %r9
.Lcopy_prevp:
    cmp     $7, %r9
    jge     .Lcopy_prevp_done
    movsd   OFF_QP(%rsp,%r9,8), %xmm0
    movsd   %xmm0, OFF_PREVP(%rsp,%r9,8)
    inc     %r9
    jmp     .Lcopy_prevp
.Lcopy_prevp_done:

    mov     OFF_C(%rsp), %r9
    inc     %r9
    mov     %r9, OFF_C(%rsp)
    jmp     .Lloop_c

.Ldone_loop:
    add     $FRAME_SIZE, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size ni_faceflux, .-ni_faceflux

.section .rodata
.align 8
.Lc_1e_99:   .double 1e-99
.Lc_1e_36:   .double 1e-36
.Lc_0_85:    .double 0.85
.Lc_0_10:    .double 0.10
.Lc_0_50:    .double 0.50
.Lc_0_75:    .double 0.75
.Lc_1_0:     .double 1.0
.Lc_0_5:     .double 0.5
.Lc_2:       .double 2.0
.Lc_3:       .double 3.0
.Lc_4:       .double 4.0
.Lc_5:       .double 5.0
.Lc_6:       .double 6.0
.Lc_7:       .double 7.0
.Lc_11:      .double 11.0
.Lc_13_12:   .double 1.0833333333333333
.Lc_0_25:    .double 0.25
.Lc_0_1:     .double 0.1
.Lc_0_3:     .double 0.3
.Lc_0_6:     .double 0.6
.align 16
.Lc_signmask: .quad 0x8000000000000000
             .quad 0
