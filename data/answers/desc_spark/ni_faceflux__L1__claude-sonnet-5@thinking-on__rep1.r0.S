/* ni_faceflux: x86-64 AT&T syntax, SysV ABI, SSE2/AVX scalar double ops */

.section .rodata
.align 16
ABSMASK:
    .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.align 8
C0:     .double 0.0
C1:     .double 1.0
C2:     .double 2.0
C3:     .double 3.0
C4:     .double 4.0
C5:     .double 5.0
C6INV:  .double 0.16666666666666666
C7:     .double 7.0
C11:    .double 11.0
C1312:  .double 1.0833333333333333
C025:   .double 0.25
C05:    .double 0.5
EPS36:  .double 1e-36
EPS99:  .double 1e-99
C085:   .double 0.85
C010:   .double 0.10
C075:   .double 0.75
C050:   .double 0.50
C01:    .double 0.1
C06:    .double 0.6
C03:    .double 0.3

.equ OFF_N,          8
.equ OFF_Q,           16
.equ OFF_SHOCK,       24
.equ OFF_HYBRID,      32
.equ OFF_TINY,        40
.equ OFF_SMALLDENS,   48
.equ OFF_SMALLPRES,   56
.equ OFF_CVISC,       64
.equ OFF_FLUX,        72
.equ OFF_FLATBASE,    80
.equ OFF_LEFTBASE,    88
.equ OFF_RIGHTBASE,   96
.equ OFF_SAVEDRSP,   104
.equ OFF_UL,         112
.equ OFF_FL,         152
.equ OFF_UR,         192
.equ OFF_FR,         232
.equ OFF_US,         272
.equ OFF_FACC,       312
.equ OFF_CA,         352
.equ OFF_CB,         392
.equ OFF_SL,         432
.equ OFF_SR,         440
.equ FIXED_SIZE,     448

.macro RECON koff
    movsd   (\koff-112)(%rax), %xmm0
    movsd   (\koff-56)(%rax), %xmm1
    movsd   \koff(%rax), %xmm2
    movsd   (\koff+56)(%rax), %xmm3
    movsd   (\koff+112)(%rax), %xmm4

    movsd   %xmm0, %xmm5
    mulsd   C2(%rip), %xmm5
    movsd   %xmm1, %xmm6
    mulsd   C7(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   C11(%rip), %xmm6
    addsd   %xmm6, %xmm5
    mulsd   C6INV(%rip), %xmm5

    movsd   %xmm2, %xmm6
    mulsd   C5(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   C2(%rip), %xmm7
    addsd   %xmm7, %xmm6
    subsd   %xmm1, %xmm6
    mulsd   C6INV(%rip), %xmm6

    movsd   %xmm2, %xmm7
    mulsd   C2(%rip), %xmm7
    movsd   %xmm3, %xmm8
    mulsd   C5(%rip), %xmm8
    addsd   %xmm8, %xmm7
    subsd   %xmm4, %xmm7
    mulsd   C6INV(%rip), %xmm7

    movsd   %xmm1, %xmm8
    mulsd   C5(%rip), %xmm8
    movsd   %xmm2, %xmm9
    mulsd   C2(%rip), %xmm9
    addsd   %xmm9, %xmm8
    subsd   %xmm0, %xmm8
    mulsd   C6INV(%rip), %xmm8

    movsd   %xmm1, %xmm9
    mulsd   C2(%rip), %xmm9
    movsd   %xmm2, %xmm10
    mulsd   C5(%rip), %xmm10
    addsd   %xmm10, %xmm9
    subsd   %xmm3, %xmm9
    mulsd   C6INV(%rip), %xmm9

    movsd   %xmm2, %xmm10
    mulsd   C11(%rip), %xmm10
    movsd   %xmm3, %xmm11
    mulsd   C7(%rip), %xmm11
    subsd   %xmm11, %xmm10
    movsd   %xmm4, %xmm11
    mulsd   C2(%rip), %xmm11
    addsd   %xmm11, %xmm10
    mulsd   C6INV(%rip), %xmm10

    movsd   %xmm1, %xmm14
    mulsd   C2(%rip), %xmm14
    movsd   %xmm0, %xmm15
    subsd   %xmm14, %xmm15
    addsd   %xmm2, %xmm15
    mulsd   %xmm15, %xmm15
    mulsd   C1312(%rip), %xmm15
    movsd   %xmm15, %xmm11

    movsd   %xmm1, %xmm14
    mulsd   C4(%rip), %xmm14
    movsd   %xmm0, %xmm15
    subsd   %xmm14, %xmm15
    movsd   %xmm2, %xmm14
    mulsd   C3(%rip), %xmm14
    addsd   %xmm14, %xmm15
    mulsd   %xmm15, %xmm15
    mulsd   C025(%rip), %xmm15
    addsd   %xmm15, %xmm11

    movsd   %xmm2, %xmm14
    mulsd   C2(%rip), %xmm14
    movsd   %xmm1, %xmm15
    subsd   %xmm14, %xmm15
    addsd   %xmm3, %xmm15
    mulsd   %xmm15, %xmm15
    mulsd   C1312(%rip), %xmm15
    movsd   %xmm15, %xmm12

    movsd   %xmm1, %xmm15
    subsd   %xmm3, %xmm15
    mulsd   %xmm15, %xmm15
    mulsd   C025(%rip), %xmm15
    addsd   %xmm15, %xmm12

    movsd   %xmm3, %xmm14
    mulsd   C2(%rip), %xmm14
    movsd   %xmm2, %xmm15
    subsd   %xmm14, %xmm15
    addsd   %xmm4, %xmm15
    mulsd   %xmm15, %xmm15
    mulsd   C1312(%rip), %xmm15
    movsd   %xmm15, %xmm13

    movsd   %xmm2, %xmm14
    mulsd   C3(%rip), %xmm14
    movsd   %xmm3, %xmm15
    mulsd   C4(%rip), %xmm15
    subsd   %xmm15, %xmm14
    movsd   %xmm4, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm14, %xmm14
    mulsd   C025(%rip), %xmm14
    addsd   %xmm14, %xmm13

    movsd   %xmm11, %xmm14
    subsd   %xmm13, %xmm14
    andpd   ABSMASK(%rip), %xmm14

    movsd   %xmm11, %xmm0
    addsd   EPS36(%rip), %xmm0
    movsd   %xmm14, %xmm15
    divsd   %xmm0, %xmm15
    movsd   C1(%rip), %xmm0
    addsd   %xmm15, %xmm0

    movsd   %xmm12, %xmm1
    addsd   EPS36(%rip), %xmm1
    movsd   %xmm14, %xmm15
    divsd   %xmm1, %xmm15
    movsd   C1(%rip), %xmm1
    addsd   %xmm15, %xmm1

    movsd   %xmm13, %xmm3
    addsd   EPS36(%rip), %xmm3
    movsd   %xmm14, %xmm15
    divsd   %xmm3, %xmm15
    movsd   C1(%rip), %xmm3
    addsd   %xmm15, %xmm3

    movsd   %xmm0, %xmm4
    mulsd   C01(%rip), %xmm4
    movsd   %xmm1, %xmm11
    mulsd   C06(%rip), %xmm11
    movsd   %xmm3, %xmm12
    mulsd   C03(%rip), %xmm12
    movsd   %xmm4, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm12, %xmm13

    movsd   %xmm4, %xmm14
    mulsd   %xmm5, %xmm14
    movsd   %xmm11, %xmm15
    mulsd   %xmm6, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm12, %xmm15
    mulsd   %xmm7, %xmm15
    addsd   %xmm15, %xmm14
    divsd   %xmm13, %xmm14

    movsd   %xmm0, %xmm4
    mulsd   C03(%rip), %xmm4
    movsd   %xmm1, %xmm11
    mulsd   C06(%rip), %xmm11
    movsd   %xmm3, %xmm12
    mulsd   C01(%rip), %xmm12
    movsd   %xmm4, %xmm13
    addsd   %xmm11, %xmm13
    addsd   %xmm12, %xmm13

    movsd   %xmm4, %xmm15
    mulsd   %xmm8, %xmm15
    movsd   %xmm11, %xmm0
    mulsd   %xmm9, %xmm0
    addsd   %xmm0, %xmm15
    movsd   %xmm12, %xmm0
    mulsd   %xmm10, %xmm0
    addsd   %xmm0, %xmm15
    divsd   %xmm13, %xmm15

    movsd   (%r8), %xmm0
    movsd   %xmm15, %xmm1
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    addsd   %xmm2, %xmm1

    movsd   %xmm14, %xmm3
    subsd   %xmm2, %xmm3
    mulsd   %xmm0, %xmm3
    addsd   %xmm2, %xmm3

    movsd   %xmm3, %xmm4
    subsd   %xmm2, %xmm4
    movsd   %xmm2, %xmm5
    subsd   %xmm1, %xmm5
    mulsd   %xmm5, %xmm4
    movsd   C0(%rip), %xmm6
    movsd   %xmm4, %xmm7
    cmpsd   $2, %xmm6, %xmm7

    movsd   %xmm2, %xmm8
    andpd   %xmm7, %xmm8
    movsd   %xmm7, %xmm9
    andnpd  %xmm1, %xmm9
    orpd    %xmm9, %xmm8

    movsd   %xmm2, %xmm10
    andpd   %xmm7, %xmm10
    movsd   %xmm7, %xmm11
    andnpd  %xmm3, %xmm11
    orpd    %xmm11, %xmm10

    movsd   %xmm8, \koff(%r9)
    movsd   %xmm10, \koff(%r10)
.endm

.section .text
.globl ni_faceflux
.type ni_faceflux,@function
ni_faceflux:
    push    %rbp
    mov     %rsp, %rbp
    sub     $FIXED_SIZE, %rsp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rsp, -OFF_SAVEDRSP(%rbp)

    mov     %rdi, -OFF_N(%rbp)
    mov     %rsi, -OFF_Q(%rbp)
    mov     %rdx, -OFF_SHOCK(%rbp)
    mov     %rcx, -OFF_HYBRID(%rbp)
    mov     %r8, -OFF_FLUX(%rbp)
    movsd   %xmm0, -OFF_TINY(%rbp)
    movsd   %xmm1, -OFF_SMALLDENS(%rbp)
    movsd   %xmm2, -OFF_SMALLPRES(%rbp)
    movsd   %xmm3, -OFF_CVISC(%rbp)

    mov     %rdi, %rbx
    mov     %rsi, %r12
    mov     %rdx, %r14
    mov     %r8, %r13

    lea     2(%rbx), %rax
    imul    $120, %rax
    add     $15, %rax
    and     $-16, %rax
    sub     %rax, %rsp
    mov     %rsp, %r15
    mov     %r15, -OFF_FLATBASE(%rbp)

    lea     2(%rbx), %rax
    imul    $8, %rax
    lea     (%r15,%rax), %r9
    mov     %r9, -OFF_LEFTBASE(%rbp)

    lea     2(%rbx), %rax
    imul    $56, %rax
    lea     (%r9,%rax), %r10
    mov     %r10, -OFF_RIGHTBASE(%rbp)

    /* ---------- Step 1: flattening ---------- */
    mov     %r12, %rax
    add     $112, %rax
    mov     %rbx, %rcx
    add     $2, %rcx
.Lflat_loop:
    movsd   -24(%rax), %xmm0
    movsd   88(%rax), %xmm1
    movsd   %xmm1, %xmm2
    subsd   %xmm0, %xmm2
    andpd   ABSMASK(%rip), %xmm2
    movsd   -80(%rax), %xmm3
    movsd   144(%rax), %xmm4
    subsd   %xmm3, %xmm4
    andpd   ABSMASK(%rip), %xmm4
    movsd   EPS99(%rip), %xmm5
    maxsd   %xmm5, %xmm4
    movsd   %xmm2, %xmm6
    divsd   %xmm4, %xmm6
    movsd   40(%rax), %xmm7
    movsd   32(%rax), %xmm8
    mulsd   %xmm8, %xmm7
    movsd   %xmm2, %xmm9
    divsd   %xmm7, %xmm9
    movsd   C085(%rip), %xmm10
    subsd   %xmm6, %xmm10
    movsd   C010(%rip), %xmm11
    divsd   %xmm11, %xmm10
    movsd   C1(%rip), %xmm11
    minsd   %xmm11, %xmm10
    movsd   C0(%rip), %xmm11
    maxsd   %xmm11, %xmm10
    movsd   C075(%rip), %xmm11
    subsd   %xmm9, %xmm11
    movsd   C050(%rip), %xmm12
    divsd   %xmm12, %xmm11
    movsd   C1(%rip), %xmm12
    minsd   %xmm12, %xmm11
    maxsd   %xmm10, %xmm11
    movsd   64(%rax), %xmm12
    movsd   8(%rax), %xmm13
    cmpsd   $1, %xmm13, %xmm12
    movsd   C1(%rip), %xmm14
    andpd   %xmm12, %xmm11
    andnpd  %xmm14, %xmm12
    orpd    %xmm12, %xmm11
    movsd   C1(%rip), %xmm14
    minsd   %xmm14, %xmm11
    movsd   %xmm11, (%r15)
    add     $56, %rax
    add     $8, %r15
    dec     %rcx
    jnz     .Lflat_loop

    /* ---------- Step 2: face states ---------- */
    mov     %r12, %rax
    add     $112, %rax
    mov     -OFF_FLATBASE(%rbp), %r8
    mov     -OFF_LEFTBASE(%rbp), %r9
    mov     -OFF_RIGHTBASE(%rbp), %r10
    mov     %rbx, %rcx
    add     $2, %rcx
.Lface_loop:
    RECON 0
    RECON 8
    RECON 16
    RECON 24
    RECON 32
    RECON 40
    RECON 48

    movsd   (%r9), %xmm0
    movsd   -OFF_SMALLDENS(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r9)
    movsd   32(%r9), %xmm0
    movsd   -OFF_SMALLPRES(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r9)
    movsd   (%r10), %xmm0
    movsd   -OFF_SMALLDENS(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, (%r10)
    movsd   32(%r10), %xmm0
    movsd   -OFF_SMALLPRES(%rbp), %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, 32(%r10)

    add     $56, %rax
    add     $8, %r8
    add     $56, %r9
    add     $56, %r10
    dec     %rcx
    jnz     .Lface_loop

    /* ---------- Step 3: Riemann flux + viscosity ---------- */
    mov     -OFF_RIGHTBASE(%rbp), %r9
    mov     -OFF_LEFTBASE(%rbp), %r10
    add     $56, %r10
    mov     %r12, %r11
    add     $112, %r11
    mov     %r12, %rdi
    add     $168, %rdi
    mov     %rbx, %rcx
    add     $1, %rcx

.Lriemann_loop:
    movsd   (%r9), %xmm0
    movsd   (%r10), %xmm1
    minsd   %xmm1, %xmm0
    movsd   32(%r9), %xmm2
    movsd   32(%r10), %xmm3
    minsd   %xmm3, %xmm2
    minsd   %xmm2, %xmm0
    movsd   -OFF_TINY(%rbp), %xmm1
    ucomisd %xmm1, %xmm0
    jb      .Lzero_case

    movsd   40(%r9), %xmm12
    mulsd   32(%r9), %xmm12
    divsd   (%r9), %xmm12
    sqrtsd  %xmm12, %xmm12
    movsd   40(%r10), %xmm13
    mulsd   32(%r10), %xmm13
    divsd   (%r10), %xmm13
    sqrtsd  %xmm13, %xmm13
    movsd   8(%r9), %xmm14
    movsd   %xmm14, %xmm0
    subsd   %xmm12, %xmm0
    movsd   8(%r10), %xmm15
    movsd   %xmm15, %xmm1
    subsd   %xmm13, %xmm1
    minsd   %xmm1, %xmm0
    movsd   %xmm0, -OFF_SL(%rbp)
    movsd   %xmm14, %xmm0
    addsd   %xmm12, %xmm0
    movsd   %xmm15, %xmm1
    addsd   %xmm13, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   %xmm0, -OFF_SR(%rbp)

    movsd   (%r9), %xmm0
    movsd   8(%r9), %xmm1
    movsd   16(%r9), %xmm2
    movsd   24(%r9), %xmm3
    movsd   32(%r9), %xmm4
    movsd   48(%r9), %xmm5
    movsd   %xmm0, -OFF_UL(%rbp)
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, -(OFF_UL+8)(%rbp)
    movsd   %xmm0, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, -(OFF_UL+16)(%rbp)
    movsd   %xmm0, %xmm8
    mulsd   %xmm3, %xmm8
    movsd   %xmm8, -(OFF_UL+24)(%rbp)
    movsd   %xmm1, %xmm9
    mulsd   %xmm1, %xmm9
    movsd   %xmm2, %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm3, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm9
    mulsd   C05(%rip), %xmm9
    mulsd   %xmm0, %xmm9
    addsd   %xmm5, %xmm9
    movsd   %xmm9, -(OFF_UL+32)(%rbp)
    movsd   %xmm0, %xmm11
    mulsd   %xmm1, %xmm11
    movsd   %xmm11, -OFF_FL(%rbp)
    movsd   %xmm6, %xmm11
    mulsd   %xmm1, %xmm11
    addsd   %xmm4, %xmm11
    movsd   %xmm11, -(OFF_FL+8)(%rbp)
    movsd   %xmm7, %xmm11
    mulsd   %xmm1, %xmm11
    movsd   %xmm11, -(OFF_FL+16)(%rbp)
    movsd   %xmm8, %xmm11
    mulsd   %xmm1, %xmm11
    movsd   %xmm11, -(OFF_FL+24)(%rbp)
    movsd   %xmm9, %xmm11
    addsd   %xmm4, %xmm11
    mulsd   %xmm1, %xmm11
    movsd   %xmm11, -(OFF_FL+32)(%rbp)

    movsd   (%r10), %xmm0
    movsd   8(%r10), %xmm1
    movsd   16(%r10), %xmm2
    movsd   24(%r10), %xmm3
    movsd   32(%r10), %xmm4
    movsd   48(%r10), %xmm5
    movsd   %xmm0, -OFF_UR(%rbp)
    movsd   %xmm0, %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, -(OFF_UR+8)(%rbp)
    movsd   %xmm0, %xmm7
    mulsd   %xmm2, %xmm7
    movsd   %xmm7, -(OFF_UR+16)(%rbp)
    movsd   %xmm0, %xmm8
    mulsd   %xmm3, %xmm8
    movsd   %xmm8, -(OFF_UR+24)(%rbp)
    movsd   %xmm1, %xmm9
    mulsd   %xmm1, %xmm9
    movsd   %xmm2, %xmm10
    mulsd   %xmm2, %xmm10
    addsd   %xmm10, %xmm9
    movsd   %xmm3, %xmm10
    mulsd   %xmm3, %xmm10
    addsd   %xmm10, %xmm9
    mulsd   C05(%rip), %xmm9
    mulsd   %xmm0, %xmm9
    addsd   %xmm5, %xmm9
    movsd   %xmm9, -(OFF_UR+32)(%rbp)
    movsd   %xmm0, %xmm11
    mulsd   %xmm1, %xmm11
    movsd   %xmm11, -OFF_FR(%rbp)
    movsd   %xmm6, %xmm11
    mulsd   %xmm1, %xmm11
    addsd   %xmm4, %xmm11
    movsd   %xmm11, -(OFF_FR+8)(%rbp)
    movsd   %xmm7, %xmm11
    mulsd   %xmm1, %xmm11
    movsd   %xmm11, -(OFF_FR+16)(%rbp)
    movsd   %xmm8, %xmm11
    mulsd   %xmm1, %xmm11
    movsd   %xmm11, -(OFF_FR+24)(%rbp)
    movsd   %xmm9, %xmm11
    addsd   %xmm4, %xmm11
    mulsd   %xmm1, %xmm11
    movsd   %xmm11, -(OFF_FR+32)(%rbp)

    mov     -OFF_HYBRID(%rbp), %rax
    test    %rax, %rax
    jz      .Lstd_branch
    mov     (%r14), %rax
    mov     8(%r14), %rdx
    or      %rdx, %rax
    jz      .Lstd_branch

    movsd   -OFF_SL(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    ja      .Lhs_FL
    movsd   -OFF_SR(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jb      .Lhs_FR

.irp OFF,0,8,16,24,32
    movsd   -OFF_SL(%rbp), %xmm1
    movsd   -OFF_SR(%rbp), %xmm2
    movsd   %xmm2, %xmm3
    subsd   %xmm1, %xmm3
    movsd   -(OFF_FL+\OFF)(%rbp), %xmm4
    mulsd   %xmm2, %xmm4
    movsd   -(OFF_FR+\OFF)(%rbp), %xmm5
    mulsd   %xmm1, %xmm5
    subsd   %xmm5, %xmm4
    movsd   -(OFF_UR+\OFF)(%rbp), %xmm6
    movsd   -(OFF_UL+\OFF)(%rbp), %xmm7
    subsd   %xmm7, %xmm6
    mulsd   %xmm2, %xmm1
    mulsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm4
    divsd   %xmm3, %xmm4
    movsd   %xmm4, -(OFF_FACC+\OFF)(%rbp)
.endr
    jmp     .Lvisc

.Lhs_FL:
.irp OFF,0,8,16,24,32
    movsd   -(OFF_FL+\OFF)(%rbp), %xmm0
    movsd   %xmm0, -(OFF_FACC+\OFF)(%rbp)
.endr
    jmp     .Lvisc

.Lhs_FR:
.irp OFF,0,8,16,24,32
    movsd   -(OFF_FR+\OFF)(%rbp), %xmm0
    movsd   %xmm0, -(OFF_FACC+\OFF)(%rbp)
.endr
    jmp     .Lvisc

.Lstd_branch:
    movsd   -OFF_SL(%rbp), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jae     .Lstd_FL
    movsd   -OFF_SR(%rbp), %xmm0
    ucomisd %xmm1, %xmm0
    jb      .Lstd_FR

    movsd   (%r9), %xmm0
    movsd   -OFF_SL(%rbp), %xmm1
    movsd   8(%r9), %xmm2
    movsd   %xmm1, %xmm3
    subsd   %xmm2, %xmm3
    mulsd   %xmm0, %xmm3
    movsd   (%r10), %xmm4
    movsd   -OFF_SR(%rbp), %xmm5
    movsd   8(%r10), %xmm6
    movsd   %xmm5, %xmm7
    subsd   %xmm6, %xmm7
    mulsd   %xmm4, %xmm7
    movsd   %xmm7, %xmm8
    mulsd   %xmm6, %xmm8
    movsd   %xmm3, %xmm9
    mulsd   %xmm2, %xmm9
    subsd   %xmm9, %xmm8
    movsd   32(%r9), %xmm9
    addsd   %xmm9, %xmm8
    movsd   32(%r10), %xmm9
    subsd   %xmm9, %xmm8
    movsd   %xmm7, %xmm9
    subsd   %xmm3, %xmm9
    movsd   %xmm8, %xmm10
    divsd   %xmm9, %xmm10
    movsd   %xmm10, %xmm11
    subsd   %xmm2, %xmm11
    mulsd   %xmm3, %xmm11
    movsd   32(%r9), %xmm12
    addsd   %xmm12, %xmm11
    xorpd   %xmm13, %xmm13
    ucomisd %xmm13, %xmm10
    jb      .Lhllc_R

    movsd   -OFF_SL(%rbp), %xmm14
    movsd   8(%r9), %xmm15
    movsd   %xmm14, %xmm0
    subsd   %xmm15, %xmm0
    movsd   %xmm14, %xmm1
    subsd   %xmm10, %xmm1
    movsd   (%r9), %xmm2
    movsd   %xmm2, %xmm3
    mulsd   %xmm0, %xmm3
    divsd   %xmm1, %xmm3
    movsd   %xmm3, -OFF_US(%rbp)
    movsd   %xmm3, %xmm4
    mulsd   %xmm10, %xmm4
    movsd   %xmm4, -(OFF_US+8)(%rbp)
    movsd   -(OFF_UL+16)(%rbp), %xmm5
    mulsd   %xmm0, %xmm5
    divsd   %xmm1, %xmm5
    movsd   %xmm5, -(OFF_US+16)(%rbp)
    movsd   -(OFF_UL+24)(%rbp), %xmm6
    mulsd   %xmm0, %xmm6
    divsd   %xmm1, %xmm6
    movsd   %xmm6, -(OFF_US+24)(%rbp)
    movsd   -(OFF_UL+32)(%rbp), %xmm7
    mulsd   %xmm0, %xmm7
    movsd   %xmm11, %xmm8
    mulsd   %xmm10, %xmm8
    addsd   %xmm8, %xmm7
    movsd   32(%r9), %xmm8
    mulsd   %xmm15, %xmm8
    subsd   %xmm8, %xmm7
    divsd   %xmm1, %xmm7
    movsd   %xmm7, -(OFF_US+32)(%rbp)

.irp OFF,0,8,16,24,32
    movsd   -(OFF_US+\OFF)(%rbp), %xmm0
    movsd   -(OFF_UL+\OFF)(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm14, %xmm0
    movsd   -(OFF_FL+\OFF)(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -(OFF_FACC+\OFF)(%rbp)
.endr
    jmp     .Lvisc

.Lhllc_R:
    movsd   -OFF_SR(%rbp), %xmm14
    movsd   8(%r10), %xmm15
    movsd   %xmm14, %xmm0
    subsd   %xmm15, %xmm0
    movsd   %xmm14, %xmm1
    subsd   %xmm10, %xmm1
    movsd   (%r10), %xmm2
    movsd   %xmm2, %xmm3
    mulsd   %xmm0, %xmm3
    divsd   %xmm1, %xmm3
    movsd   %xmm3, -OFF_US(%rbp)
    movsd   %xmm3, %xmm4
    mulsd   %xmm10, %xmm4
    movsd   %xmm4, -(OFF_US+8)(%rbp)
    movsd   -(OFF_UR+16)(%rbp), %xmm5
    mulsd   %xmm0, %xmm5
    divsd   %xmm1, %xmm5
    movsd   %xmm5, -(OFF_US+16)(%rbp)
    movsd   -(OFF_UR+24)(%rbp), %xmm6
    mulsd   %xmm0, %xmm6
    divsd   %xmm1, %xmm6
    movsd   %xmm6, -(OFF_US+24)(%rbp)
    movsd   -(OFF_UR+32)(%rbp), %xmm7
    mulsd   %xmm0, %xmm7
    movsd   %xmm11, %xmm8
    mulsd   %xmm10, %xmm8
    addsd   %xmm8, %xmm7
    movsd   32(%r10), %xmm8
    mulsd   %xmm15, %xmm8
    subsd   %xmm8, %xmm7
    divsd   %xmm1, %xmm7
    movsd   %xmm7, -(OFF_US+32)(%rbp)

.irp OFF,0,8,16,24,32
    movsd   -(OFF_US+\OFF)(%rbp), %xmm0
    movsd   -(OFF_UR+\OFF)(%rbp), %xmm1
    subsd   %xmm1, %xmm0
    mulsd   %xmm14, %xmm0
    movsd   -(OFF_FR+\OFF)(%rbp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, -(OFF_FACC+\OFF)(%rbp)
.endr
    jmp     .Lvisc

.Lstd_FL:
.irp OFF,0,8,16,24,32
    movsd   -(OFF_FL+\OFF)(%rbp), %xmm0
    movsd   %xmm0, -(OFF_FACC+\OFF)(%rbp)
.endr
    jmp     .Lvisc

.Lstd_FR:
.irp OFF,0,8,16,24,32
    movsd   -(OFF_FR+\OFF)(%rbp), %xmm0
    movsd   %xmm0, -(OFF_FACC+\OFF)(%rbp)
.endr
    jmp     .Lvisc

.Lzero_case:
    xorpd   %xmm0, %xmm0
.irp OFF,0,8,16,24,32
    movsd   %xmm0, -(OFF_FACC+\OFF)(%rbp)
.endr

.Lvisc:
    movsd   8(%r11), %xmm0
    movsd   8(%rdi), %xmm1
    subsd   %xmm1, %xmm0
    xorpd   %xmm2, %xmm2
    maxsd   %xmm2, %xmm0
    movsd   -OFF_CVISC(%rbp), %xmm3
    mulsd   %xmm3, %xmm0

    movsd   (%r11), %xmm4
    movsd   8(%r11), %xmm5
    movsd   16(%r11), %xmm6
    movsd   24(%r11), %xmm7
    movsd   48(%r11), %xmm8
    movsd   %xmm4, -OFF_CA(%rbp)
    movsd   %xmm4, %xmm9
    mulsd   %xmm5, %xmm9
    movsd   %xmm9, -(OFF_CA+8)(%rbp)
    movsd   %xmm4, %xmm10
    mulsd   %xmm6, %xmm10
    movsd   %xmm10, -(OFF_CA+16)(%rbp)
    movsd   %xmm4, %xmm11
    mulsd   %xmm7, %xmm11
    movsd   %xmm11, -(OFF_CA+24)(%rbp)
    movsd   %xmm5, %xmm12
    mulsd   %xmm5, %xmm12
    movsd   %xmm6, %xmm13
    mulsd   %xmm6, %xmm13
    addsd   %xmm13, %xmm12
    movsd   %xmm7, %xmm13
    mulsd   %xmm7, %xmm13
    addsd   %xmm13, %xmm12
    mulsd   C05(%rip), %xmm12
    mulsd   %xmm4, %xmm12
    addsd   %xmm8, %xmm12
    movsd   %xmm12, -(OFF_CA+32)(%rbp)

    movsd   (%rdi), %xmm4
    movsd   8(%rdi), %xmm5
    movsd   16(%rdi), %xmm6
    movsd   24(%rdi), %xmm7
    movsd   48(%rdi), %xmm8
    movsd   %xmm4, -OFF_CB(%rbp)
    movsd   %xmm4, %xmm9
    mulsd   %xmm5, %xmm9
    movsd   %xmm9, -(OFF_CB+8)(%rbp)
    movsd   %xmm4, %xmm10
    mulsd   %xmm6, %xmm10
    movsd   %xmm10, -(OFF_CB+16)(%rbp)
    movsd   %xmm4, %xmm11
    mulsd   %xmm7, %xmm11
    movsd   %xmm11, -(OFF_CB+24)(%rbp)
    movsd   %xmm5, %xmm12
    mulsd   %xmm5, %xmm12
    movsd   %xmm6, %xmm13
    mulsd   %xmm6, %xmm13
    addsd   %xmm13, %xmm12
    movsd   %xmm7, %xmm13
    mulsd   %xmm7, %xmm13
    addsd   %xmm13, %xmm12
    mulsd   C05(%rip), %xmm12
    mulsd   %xmm4, %xmm12
    addsd   %xmm8, %xmm12
    movsd   %xmm12, -(OFF_CB+32)(%rbp)

.irp OFF,0,8,16,24,32
    movsd   -(OFF_CA+\OFF)(%rbp), %xmm1
    movsd   -(OFF_CB+\OFF)(%rbp), %xmm2
    subsd   %xmm2, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   -(OFF_FACC+\OFF)(%rbp), %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, \OFF(%r13)
.endr

    add     $56, %r9
    add     $56, %r10
    add     $56, %r11
    add     $56, %rdi
    add     $8, %r14
    add     $40, %r13
    dec     %rcx
    jnz     .Lriemann_loop

    mov     -OFF_SAVEDRSP(%rbp), %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    add     $FIXED_SIZE, %rsp
    pop     %rbp
    ret
.size ni_faceflux, .-ni_faceflux
