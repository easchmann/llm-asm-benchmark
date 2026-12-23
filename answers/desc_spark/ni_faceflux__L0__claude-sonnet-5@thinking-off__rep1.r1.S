/* ni_faceflux.S
 * x86-64 AT&T syntax, GNU assembler, System V ABI, Linux.
 */
.text

#define DENS 0
#define VELX 1
#define VELY 2
#define VELZ 3
#define PRES 4
#define GAMC 5
#define RHOE 6

.align 16
flattening:
    lea     3(%rsi), %rax
    imul    $56, %rax
    lea     (%rdi,%rax), %rcx

    movsd   56+32(%rcx), %xmm0
    movsd   -56+32(%rcx), %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm2
    xorpd   %xmm3, %xmm3
    subsd   %xmm2, %xmm3
    maxsd   %xmm3, %xmm2

    movsd   112+32(%rcx), %xmm0
    movsd   -112+32(%rcx), %xmm1
    subsd   %xmm1, %xmm0
    movapd  %xmm0, %xmm4
    xorpd   %xmm3, %xmm3
    subsd   %xmm4, %xmm3
    maxsd   %xmm3, %xmm4

    movsd   .Lc_1em99(%rip), %xmm5
    maxsd   %xmm5, %xmm4
    movapd  %xmm2, %xmm6
    divsd   %xmm4, %xmm6

    movsd   40(%rcx), %xmm1
    mulsd   32(%rcx), %xmm1
    movapd  %xmm2, %xmm7
    divsd   %xmm1, %xmm7

    movsd   .Lc_085(%rip), %xmm0
    subsd   %xmm6, %xmm0
    movsd   .Lc_010(%rip), %xmm1
    divsd   %xmm1, %xmm0
    movsd   .Lc_1(%rip), %xmm1
    minsd   %xmm1, %xmm0
    xorpd   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0

    movsd   .Lc_1(%rip), %xmm3

    movsd   56+8(%rcx), %xmm1
    movsd   8(%rcx), %xmm2
    comisd  %xmm2, %xmm1
    jae     .Lflat_skip

    movsd   .Lc_075(%rip), %xmm4
    subsd   %xmm7, %xmm4
    movsd   .Lc_050(%rip), %xmm5
    divsd   %xmm5, %xmm4
    movsd   .Lc_1(%rip), %xmm5
    minsd   %xmm5, %xmm4

    movapd  %xmm0, %xmm3
    maxsd   %xmm4, %xmm3

.Lflat_skip:
    movsd   .Lc_1(%rip), %xmm1
    minsd   %xmm1, %xmm3
    movapd  %xmm3, %xmm0
    ret

.align 16
reconstruct:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $96, %rsp
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)

    mov     %rdx, %r12
    mov     %rcx, %r13

    lea     3(%rsi), %rax
    imul    $56, %rax
    lea     (%rdi,%rax), %r14

    xor     %r15, %r15

.Lrec_loop:
    mov     %r15, %rax
    shl     $3, %rax
    lea     (%r14,%rax), %rbx

    movsd   -112(%rbx), %xmm0
    movsd   -56(%rbx), %xmm1
    movsd   (%rbx), %xmm2
    movsd   56(%rbx), %xmm3
    movsd   112(%rbx), %xmm4
    movsd   %xmm2, 88(%rsp)

    movsd   .Lc_2(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   .Lc_7(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   .Lc_11(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lc_6(%rip), %xmm6
    divsd   %xmm6, %xmm5
    movsd   %xmm5, 24(%rsp)

    xorpd   %xmm6, %xmm6
    subsd   %xmm1, %xmm6
    movsd   .Lc_5(%rip), %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    movsd   .Lc_2(%rip), %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6
    movsd   .Lc_6(%rip), %xmm7
    divsd   %xmm7, %xmm6
    movsd   %xmm6, 32(%rsp)

    movsd   .Lc_2(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   .Lc_5(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm4, %xmm5
    movsd   .Lc_6(%rip), %xmm6
    divsd   %xmm6, %xmm5
    movsd   %xmm5, 40(%rsp)

    xorpd   %xmm5, %xmm5
    subsd   %xmm0, %xmm5
    movsd   .Lc_5(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lc_2(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lc_6(%rip), %xmm6
    divsd   %xmm6, %xmm5
    movsd   %xmm5, 48(%rsp)

    movsd   .Lc_2(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   .Lc_5(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    subsd   %xmm3, %xmm5
    movsd   .Lc_6(%rip), %xmm6
    divsd   %xmm6, %xmm5
    movsd   %xmm5, 56(%rsp)

    movsd   .Lc_11(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   .Lc_7(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    movsd   .Lc_2(%rip), %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    movsd   .Lc_6(%rip), %xmm6
    divsd   %xmm6, %xmm5
    movsd   %xmm5, 64(%rsp)

    movapd  %xmm0, %xmm5
    movsd   .Lc_2(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5
    movapd  %xmm0, %xmm6
    movsd   .Lc_4(%rip), %xmm7
    mulsd   %xmm1, %xmm7
    subsd   %xmm7, %xmm6
    movsd   .Lc_3(%rip), %xmm7
    mulsd   %xmm2, %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm5, %xmm5
    movsd   .Lc_13_12(%rip), %xmm7
    mulsd   %xmm5, %xmm7
    mulsd   %xmm6, %xmm6
    movsd   .Lc_025(%rip), %xmm4
    mulsd   %xmm6, %xmm4
    addsd   %xmm4, %xmm7
    movsd   %xmm7, 72(%rsp)

    movsd   -112(%rbx), %xmm0
    movsd   -56(%rbx), %xmm1
    movsd   (%rbx), %xmm2
    movsd   56(%rbx), %xmm3
    movsd   112(%rbx), %xmm4

    movapd  %xmm1, %xmm5
    movsd   .Lc_2(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    movapd  %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm5, %xmm5
    movsd   .Lc_13_12(%rip), %xmm7
    mulsd   %xmm5, %xmm7
    mulsd   %xmm6, %xmm6
    movsd   .Lc_025(%rip), %xmm4
    mulsd   %xmm6, %xmm4
    addsd   %xmm4, %xmm7
    movsd   %xmm7, 80(%rsp)

    movsd   -112(%rbx), %xmm0
    movsd   -56(%rbx), %xmm1
    movsd   (%rbx), %xmm2
    movsd   56(%rbx), %xmm3
    movsd   112(%rbx), %xmm4

    movapd  %xmm2, %xmm5
    movsd   .Lc_2(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    movsd   .Lc_3(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    movsd   .Lc_4(%rip), %xmm7
    mulsd   %xmm3, %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm5, %xmm5
    movsd   .Lc_13_12(%rip), %xmm7
    mulsd   %xmm5, %xmm7
    mulsd   %xmm6, %xmm6
    movsd   .Lc_025(%rip), %xmm4
    mulsd   %xmm6, %xmm4
    addsd   %xmm4, %xmm7

    movsd   72(%rsp), %xmm5
    movsd   80(%rsp), %xmm6

    movapd  %xmm5, %xmm0
    subsd   %xmm7, %xmm0
    movapd  %xmm0, %xmm1
    xorpd   %xmm2, %xmm2
    subsd   %xmm1, %xmm2
    maxsd   %xmm2, %xmm1

    movsd   .Lc_1em36(%rip), %xmm2
    movapd  %xmm5, %xmm3
    addsd   %xmm2, %xmm3
    movapd  %xmm1, %xmm4
    divsd   %xmm3, %xmm4
    movsd   .Lc_1(%rip), %xmm3
    addsd   %xmm4, %xmm3
    movsd   %xmm3, 72(%rsp)

    movapd  %xmm6, %xmm3
    addsd   %xmm2, %xmm3
    movapd  %xmm1, %xmm4
    divsd   %xmm3, %xmm4
    movsd   .Lc_1(%rip), %xmm3
    addsd   %xmm4, %xmm3
    movsd   %xmm3, 80(%rsp)

    movapd  %xmm7, %xmm3
    addsd   %xmm2, %xmm3
    movapd  %xmm1, %xmm4
    divsd   %xmm3, %xmm4
    movsd   .Lc_1(%rip), %xmm3
    addsd   %xmm4, %xmm3
    movapd  %xmm3, %xmm7

    movsd   72(%rsp), %xmm5
    movsd   80(%rsp), %xmm6

    movsd   .Lc_01(%rip), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   .Lc_06(%rip), %xmm1
    mulsd   %xmm6, %xmm1
    movsd   .Lc_03(%rip), %xmm2
    mulsd   %xmm7, %xmm2
    movapd  %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3

    divsd   %xmm3, %xmm0
    divsd   %xmm3, %xmm1
    divsd   %xmm3, %xmm2

    mulsd   24(%rsp), %xmm0
    mulsd   32(%rsp), %xmm1
    mulsd   40(%rsp), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    movapd  %xmm0, %xmm8

    movsd   .Lc_03(%rip), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   .Lc_06(%rip), %xmm1
    mulsd   %xmm6, %xmm1
    movsd   .Lc_01(%rip), %xmm2
    mulsd   %xmm7, %xmm2
    movapd  %xmm0, %xmm3
    addsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3

    divsd   %xmm3, %xmm0
    divsd   %xmm3, %xmm1
    divsd   %xmm3, %xmm2

    mulsd   48(%rsp), %xmm0
    mulsd   56(%rsp), %xmm1
    mulsd   64(%rsp), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    movapd  %xmm0, %xmm9

    movsd   88(%rsp), %xmm2
    movsd   0(%rsp), %xmm3
    movsd   .Lc_1(%rip), %xmm4
    subsd   %xmm3, %xmm4

    movapd  %xmm9, %xmm0
    mulsd   %xmm3, %xmm0
    movapd  %xmm4, %xmm1
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    movapd  %xmm8, %xmm5
    mulsd   %xmm3, %xmm5
    movapd  %xmm4, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5

    movapd  %xmm5, %xmm7
    subsd   %xmm2, %xmm7
    movapd  %xmm2, %xmm8
    subsd   %xmm0, %xmm8
    mulsd   %xmm8, %xmm7
    xorpd   %xmm9, %xmm9
    comisd  %xmm9, %xmm7
    ja      .Lrec_keep

    movapd  %xmm2, %xmm0
    movapd  %xmm2, %xmm5

.Lrec_keep:
    mov     %r15, %rax
    shl     $3, %rax
    movsd   %xmm0, (%r12,%rax)
    movsd   %xmm5, (%r13,%rax)

    inc     %r15
    cmp     $7, %r15
    jl      .Lrec_loop

    movsd   8(%rsp), %xmm1
    movsd   16(%rsp), %xmm2

    movsd   (%r12), %xmm0
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r12)

    movsd   32(%r12), %xmm0
    maxsd   %xmm2, %xmm0
    movsd   %xmm0, 32(%r12)

    movsd   (%r13), %xmm0
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13)

    movsd   32(%r13), %xmm0
    maxsd   %xmm2, %xmm0
    movsd   %xmm0, 32(%r13)

    add     $96, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.align 16
cons_fn:
    movsd   DENS*8(%rdi), %xmm0
    movsd   %xmm0, (%rsi)

    movsd   VELX*8(%rdi), %xmm1
    movapd  %xmm0, %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, 8(%rsi)

    movsd   VELY*8(%rdi), %xmm3
    movapd  %xmm0, %xmm4
    mulsd   %xmm3, %xmm4
    movsd   %xmm4, 16(%rsi)

    movsd   VELZ*8(%rdi), %xmm5
    movapd  %xmm0, %xmm6
    mulsd   %xmm5, %xmm6
    movsd   %xmm6, 24(%rsi)

    mulsd   %xmm1, %xmm1
    mulsd   %xmm3, %xmm3
    mulsd   %xmm5, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1
    movsd   .Lc_05(%rip), %xmm7
    mulsd   %xmm0, %xmm7
    mulsd   %xmm1, %xmm7
    addsd   RHOE*8(%rdi), %xmm7
    movsd   %xmm7, 32(%rsi)
    ret

.align 16
phys_fn:
    movsd   VELX*8(%rdi), %xmm0
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdx)

    movsd   8(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   PRES*8(%rdi), %xmm1
    movsd   %xmm1, 8(%rdx)

    movsd   16(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 16(%rdx)

    movsd   24(%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 24(%rdx)

    movsd   32(%rsi), %xmm1
    addsd   PRES*8(%rdi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%rdx)
    ret

.align 16
star_fn:
    movsd   VELX*8(%rdi), %xmm3
    movapd  %xmm0, %xmm4
    subsd   %xmm3, %xmm4
    movapd  %xmm0, %xmm5
    subsd   %xmm1, %xmm5

    movsd   DENS*8(%rdi), %xmm6
    mulsd   %xmm4, %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, (%rdx)

    movsd   16(%rsi), %xmm7
    mulsd   %xmm4, %xmm7
    divsd   %xmm5, %xmm7
    movsd   %xmm7, 16(%rdx)

    movsd   24(%rsi), %xmm8
    mulsd   %xmm4, %xmm8
    divsd   %xmm5, %xmm8
    movsd   %xmm8, 24(%rdx)

    movapd  %xmm6, %xmm9
    mulsd   %xmm1, %xmm9
    movsd   %xmm9, 8(%rdx)

    movsd   32(%rsi), %xmm10
    mulsd   %xmm4, %xmm10
    movapd  %xmm2, %xmm11
    mulsd   %xmm1, %xmm11
    addsd   %xmm11, %xmm10
    movsd   PRES*8(%rdi), %xmm12
    mulsd   %xmm3, %xmm12
    subsd   %xmm12, %xmm10
    divsd   %xmm5, %xmm10
    movsd   %xmm10, 32(%rdx)
    ret

/* riemann: F = riemann(L, R, hll, tiny)
 * stack layout within 256 bytes:
 *  0..39   ul[5]
 *  40..79  ur[5]
 *  80..119 fl[5]
 *  120..159 fr[5]
 *  160..199 us[5]
 *  200     sl
 *  208     sr
 *  216     contact
 *  224     pstar
 *  232     lm
 *  240     rm
 */
.align 16
riemann:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $256, %rsp

    mov     %rdi, %r12
    mov     %rsi, %r13
    mov     %rdx, %r14
    mov     %rcx, %r15
    movapd  %xmm0, %xmm15

    movsd   DENS*8(%r12), %xmm0
    movsd   DENS*8(%r13), %xmm1
    minsd   %xmm1, %xmm0
    movsd   PRES*8(%r12), %xmm1
    minsd   %xmm1, %xmm0
    movsd   PRES*8(%r13), %xmm1
    minsd   %xmm1, %xmm0

    comisd  %xmm15, %xmm0
    jae     .Lrie_notiny

    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r15)
    movsd   %xmm0, 8(%r15)
    movsd   %xmm0, 16(%r15)
    movsd   %xmm0, 24(%r15)
    movsd   %xmm0, 32(%r15)
    jmp     .Lrie_done

.Lrie_notiny:
    movsd   GAMC*8(%r12), %xmm1
    mulsd   PRES*8(%r12), %xmm1
    divsd   DENS*8(%r12), %xmm1
    sqrtsd  %xmm1, %xmm1
    movapd  %xmm1, %xmm14

    movsd   GAMC*8(%r13), %xmm2
    mulsd   PRES*8(%r13), %xmm2
    divsd   DENS*8(%r13), %xmm2
    sqrtsd  %xmm2, %xmm2
    movapd  %xmm2, %xmm13

    movsd   VELX*8(%r12), %xmm3
    subsd   %xmm14, %xmm3
    movsd   VELX*8(%r13), %xmm4
    subsd   %xmm13, %xmm4
    movapd  %xmm3, %xmm5
    minsd   %xmm4, %xmm5

    movsd   VELX*8(%r12), %xmm6
    addsd   %xmm14, %xmm6
    movsd   VELX*8(%r13), %xmm7
    addsd   %xmm13, %xmm7
    movapd  %xmm6, %xmm8
    maxsd   %xmm7, %xmm8

    movsd   %xmm5, 200(%rsp)
    movsd   %xmm8, 208(%rsp)

    lea     0(%rsp), %rsi
    mov     %r12, %rdi
    call    cons_fn

    lea     40(%rsp), %rsi
    mov     %r13, %rdi
    call    cons_fn

    mov     %r12, %rdi
    lea     0(%rsp), %rsi
    lea     80(%rsp), %rdx
    call    phys_fn

    mov     %r13, %rdi
    lea     40(%rsp), %rsi
    lea     120(%rsp), %rdx
    call    phys_fn

    movsd   200(%rsp), %xmm5
    movsd   208(%rsp), %xmm8

    test    %r14, %r14
    jz      .Lrie_hll_else

    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm5
    ja      .Lrie_hll_sl

    comisd  %xmm0, %xmm8
    jb      .Lrie_hll_sr

    mov     $0, %rcx
.Lrie_hllavg_loop:
    mov     %rcx, %rax
    shl     $3, %rax
    movsd   80(%rsp,%rax), %xmm1
    movsd   120(%rsp,%rax), %xmm2
    movsd   40(%rsp,%rax), %xmm3
    movsd   0(%rsp,%rax), %xmm4
    subsd   %xmm4, %xmm3

    movapd  %xmm8, %xmm6
    mulsd   %xmm1, %xmm6
    movapd  %xmm5, %xmm7
    mulsd   %xmm2, %xmm7
    subsd   %xmm7, %xmm6
    movapd  %xmm8, %xmm7
    mulsd   %xmm5, %xmm7
    mulsd   %xmm3, %xmm7
    addsd   %xmm7, %xmm6
    movapd  %xmm8, %xmm7
    subsd   %xmm5, %xmm7
    divsd   %xmm7, %xmm6
    movsd   %xmm6, (%r15,%rax)

    inc     %rcx
    cmp     $5, %rcx
    jl      .Lrie_hllavg_loop
    jmp     .Lrie_done

.Lrie_hll_sl:
    mov     $0, %rcx
.Lrie_hll_sl_loop:
    mov     %rcx, %rax
    shl     $3, %rax
    movsd   80(%rsp,%rax), %xmm0
    movsd   %xmm0, (%r15,%rax)
    inc     %rcx
    cmp     $5, %rcx
    jl      .Lrie_hll_sl_loop
    jmp     .Lrie_done

.Lrie_hll_sr:
    mov     $0, %rcx
.Lrie_hll_sr_loop:
    mov     %rcx, %rax
    shl     $3, %rax
    movsd   120(%rsp,%rax), %xmm0
    movsd   %xmm0, (%r15,%rax)
    inc     %rcx
    cmp     $5, %rcx
    jl      .Lrie_hll_sr_loop
    jmp     .Lrie_done

.Lrie_hll_else:
    xorpd   %xmm0, %xmm0
    comisd  %xmm0, %xmm5
    jb      .Lrie_nh_checksr

    mov     $0, %rcx
.Lrie_nh_sl_loop:
    mov     %rcx, %rax
    shl     $3, %rax
    movsd   80(%rsp,%rax), %xmm0
    movsd   %xmm0, (%r15,%rax)
    inc     %rcx
    cmp     $5, %rcx
    jl      .Lrie_nh_sl_loop
    jmp     .Lrie_done

.Lrie_nh_checksr:
    comisd  %xmm0, %xmm8
    jae     .Lrie_nh_star

    mov     $0, %rcx
.Lrie_nh_sr_loop:
    mov     %rcx, %rax
    shl     $3, %rax
    movsd   120(%rsp,%rax), %xmm0
    movsd   %xmm0, (%r15,%rax)
    inc     %rcx
    cmp     $5, %rcx
    jl      .Lrie_nh_sr_loop
    jmp     .Lrie_done

.Lrie_nh_star:
    movsd   DENS*8(%r12), %xmm0
    movapd  %xmm5, %xmm1
    subsd   VELX*8(%r12), %xmm1
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 232(%rsp)        /* lm */

    movsd   DENS*8(%r13), %xmm2
    movapd  %xmm8, %xmm3
    subsd   VELX*8(%r13), %xmm3
    mulsd   %xmm3, %xmm2
    movsd   %xmm2, 240(%rsp)        /* rm */

    movapd  %xmm2, %xmm4
    mulsd   VELX*8(%r13), %xmm4
    movapd  %xmm0, %xmm6
    mulsd   VELX*8(%r12), %xmm6
    subsd   %xmm6, %xmm4
    addsd   PRES*8(%r12), %xmm4
    subsd   PRES*8(%r13), %xmm4
    movapd  %xmm2, %xmm7
    subsd   %xmm0, %xmm7
    divsd   %xmm7, %xmm4
    movsd   %xmm4, 216(%rsp)        /* contact */

    movapd  %xmm4, %xmm1
    subsd   VELX*8(%r12), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   PRES*8(%r12), %xmm1
    movsd   %xmm1, 224(%rsp)        /* pstar */

    xorpd   %xmm2, %xmm2
    comisd  %xmm2, %xmm4
    jb      .Lrie_nh_right_star

    mov     %r12, %rdi
    lea     0(%rsp), %rsi
    movsd   200(%rsp), %xmm0        /* sl */
    movsd   216(%rsp), %xmm1        /* contact */
    movsd   224(%rsp), %xmm2        /* pstar */
    lea     160(%rsp), %rdx
    call    star_fn

    mov     $0, %rcx
.Lrie_nh_leftF_loop:
    mov     %rcx, %rax
    shl     $3, %rax
    movsd   160(%rsp,%rax), %xmm0
    movsd   0(%rsp,%rax), %xmm1
    subsd   %xmm1, %xmm0
    movsd   200(%rsp), %xmm2        /* sl */
    mulsd   %xmm2, %xmm0
    addsd   80(%rsp,%rax), %xmm0
    movsd   %xmm0, (%r15,%rax)
    inc     %rcx
    cmp     $5, %rcx
    jl      .Lrie_nh_leftF_loop
    jmp     .Lrie_done

.Lrie_nh_right_star:
    mov     %r13, %rdi
    lea     40(%rsp), %rsi
    movsd   208(%rsp), %xmm0        /* sr */
    movsd   216(%rsp), %xmm1
    movsd   224(%rsp), %xmm2
    lea     160(%rsp), %rdx
    call    star_fn

    mov     $0, %rcx
.Lrie_nh_rightF_loop:
    mov     %rcx, %rax
    shl     $3, %rax
    movsd   160(%rsp,%rax), %xmm0
    movsd   40(%rsp,%rax), %xmm1
    subsd   %xmm1, %xmm0
    movsd   208(%rsp), %xmm2        /* sr */
    mulsd   %xmm2, %xmm0
    addsd   120(%rsp,%rax), %xmm0
    movsd   %xmm0, (%r15,%rax)
    inc     %rcx
    cmp     $5, %rcx
    jl      .Lrie_nh_rightF_loop

.Lrie_done:
    add     $256, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

/* ===================================================================
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux)
 * Integer args: rdi=n, rsi=q, rdx=shock, rcx=hybrid
 * Double args:  xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc
 * Pointer arg:  r8 = flux
 * =================================================================== */
.align 16
.globl ni_faceflux
.type ni_faceflux,@function
ni_faceflux:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    sub     $416, %rsp
    /* frame layout relative to rsp:
       0    n
       8    q
       16   shock
       24   hybrid
       32   tiny
       40   smalldens
       48   smallpres
       56   cvisc
       64   flux
       72   c
       80..135  prevp[7]
       136..191 qm[7]
       192..247 qp[7]
       248..287 ua[5]
       288..327 ub[5]
       328  nu
    */
    mov     %rdi, 0(%rsp)
    mov     %rsi, 8(%rsp)
    mov     %rdx, 16(%rsp)
    mov     %rcx, 24(%rsp)
    movsd   %xmm0, 32(%rsp)
    movsd   %xmm1, 40(%rsp)
    movsd   %xmm2, 48(%rsp)
    movsd   %xmm3, 56(%rsp)
    mov     %r8, 64(%rsp)

    mov     $-1, %rax
    mov     %rax, 72(%rsp)

.Lmain_loop:
    mov     72(%rsp), %rax
    mov     0(%rsp), %rbx
    cmp     %rbx, %rax
    jg      .Lmain_done

    mov     8(%rsp), %rdi
    mov     72(%rsp), %rsi
    call    flattening
    /* xmm0 = f */

    mov     8(%rsp), %rdi
    mov     72(%rsp), %rsi
    movsd   40(%rsp), %xmm1
    movsd   48(%rsp), %xmm2
    lea     136(%rsp), %rdx
    lea     192(%rsp), %rcx
    call    reconstruct

    mov     72(%rsp), %rax
    cmp     $0, %rax
    jl      .Lmain_noflux

    mov     64(%rsp), %rbx
    mov     72(%rsp), %rax
    imul    $40, %rax
    add     %rax, %rbx             /* F pointer */

    mov     24(%rsp), %rcx         /* hybrid */
    xor     %r9, %r9
    test    %rcx, %rcx
    jz      .Lmain_hll_done

    mov     16(%rsp), %rdx         /* shock base */
    mov     72(%rsp), %rax         /* c */
    mov     %rax, %r10
    mov     (%rdx,%r10,8), %r11    /* shock[c] -> array index c corresponds to shock[c+0]? */
    /* shock[i+1] is cell i; so cell c is at index c+1; cell c+1 is at index c+2 */
    mov     72(%rsp), %rax
    lea     1(%rax), %r10
    mov     (%rdx,%r10,8), %r11    /* shock[c+1] = cell c */
    lea     2(%rax), %r12
    mov     (%rdx,%r12,8), %r13    /* shock[c+2] = cell c+1 */
    or      %r13, %r11
    mov     24(%rsp), %rcx
    and     %rcx, %r11
    mov     %r11, %r9

.Lmain_hll_done:
    lea     80(%rsp), %rdi
    lea     136(%rsp), %rsi
    mov     %r9, %rdx
    movsd   32(%rsp), %xmm0
    mov     %rbx, %rcx
    call    riemann

    movsd   56(%rsp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .Lmain_nocvisc

    mov     8(%rsp), %rsi
    mov     72(%rsp), %rax
    dec     %rax
    lea     3(%rax), %rax
    imul    $56, %rax
    lea     (%rsi,%rax), %r12       /* a = &Q(c-1,0) */

    mov     72(%rsp), %rax
    lea     3(%rax), %rax
    imul    $56, %rax
    lea     (%rsi,%rax), %r13       /* b = &Q(c,0) */

    movsd   8(%r12), %xmm2          /* a.velx */
    movsd   8(%r13), %xmm3          /* b.velx */
    subsd   %xmm3, %xmm2            /* d */
    xorpd   %xmm4, %xmm4
    maxsd   %xmm4, %xmm2            /* max(d,0) */
    mulsd   56(%rsp), %xmm2         /* nu */
    movsd   %xmm2, 328(%rsp)

    mov     %r12, %rdi
    lea     248(%rsp), %rsi
    call    cons_fn

    mov     %r13, %rdi
    lea     288(%rsp), %rsi
    call    cons_fn

    movsd   328(%rsp), %xmm2
    mov     $0, %rcx
.Lmain_cvisc_loop:
    mov     %rcx, %rax
    shl     $3, %rax
    movsd   248(%rsp,%rax), %xmm3
    movsd   288(%rsp,%rax), %xmm4
    subsd   %xmm4, %xmm3
    mulsd   %xmm2, %xmm3
    movsd   (%rbx,%rax), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rbx,%rax)
    inc     %rcx
    cmp     $5, %rcx
    jl      .Lmain_cvisc_loop

.Lmain_nocvisc:

.Lmain_noflux:
    mov     $0, %rcx
.Lmain_copy_loop:
    mov     %rcx, %rax
    shl     $3, %rax
    movsd   192(%rsp,%rax), %xmm0
    movsd   %xmm0, 80(%rsp,%rax)
    inc     %rcx
    cmp     $7, %rcx
    jl      .Lmain_copy_loop

    mov     72(%rsp), %rax
    inc     %rax
    mov     %rax, 72(%rsp)
    jmp     .Lmain_loop

.Lmain_done:
    add     $416, %rsp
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
.Lc_1em99:    .double 1e-99
.Lc_1em36:    .double 1e-36
.Lc_085:      .double 0.85
.Lc_010:      .double 0.10
.Lc_075:      .double 0.75
.Lc_050:      .double 0.50
.Lc_1:        .double 1.0
.Lc_2:        .double 2.0
.Lc_3:        .double 3.0
.Lc_4:        .double 4.0
.Lc_5:        .double 5.0
.Lc_6:        .double 6.0
.Lc_7:        .double 7.0
.Lc_11:       .double 11.0
.Lc_13_12:    .double 1.0833333333333333
.Lc_025:      .double 0.25
.Lc_01:       .double 0.1
.Lc_03:       .double 0.3
.Lc_06:       .double 0.6
.Lc_05:       .double 0.5
