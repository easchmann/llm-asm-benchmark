    .text
    .globl ni_faceflux
    .type ni_faceflux,@function

    .equ PV, 0
    .equ QM, 56
    .equ QP, 112
    .equ UL, 168
    .equ UR, 208
    .equ FL, 248
    .equ FR, 288
    .equ US, 328
    .equ S_F, 368
    .equ S_OMF, 376
    .equ S_K, 384
    .equ S_TINY, 392
    .equ S_SD, 400
    .equ S_SP, 408
    .equ S_CV, 416

    .macro CONS sr, so, dof
    movsd \so+0(\sr), %xmm0
    movsd %xmm0, \dof+0(%rsp)
    movsd \so+8(\sr), %xmm1
    movsd \so+16(\sr), %xmm2
    movsd \so+24(\sr), %xmm3
    movapd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, \dof+8(%rsp)
    movapd %xmm0, %xmm4
    mulsd %xmm2, %xmm4
    movsd %xmm4, \dof+16(%rsp)
    movapd %xmm0, %xmm4
    mulsd %xmm3, %xmm4
    movsd %xmm4, \dof+24(%rsp)
    mulsd %xmm1, %xmm1
    mulsd %xmm2, %xmm2
    mulsd %xmm3, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    movsd C05(%rip), %xmm4
    mulsd %xmm0, %xmm4
    mulsd %xmm1, %xmm4
    addsd \so+48(\sr), %xmm4
    movsd %xmm4, \dof+32(%rsp)
    .endm

    .macro PHYS qo, uo, fo
    movsd \qo+8(%rsp), %xmm0
    movsd \qo+32(%rsp), %xmm1
    movsd \uo+0(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, \fo+0(%rsp)
    movsd \uo+8(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, \fo+8(%rsp)
    movsd \uo+16(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, \fo+16(%rsp)
    movsd \uo+24(%rsp), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, \fo+24(%rsp)
    movsd \uo+32(%rsp), %xmm2
    addsd %xmm1, %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, \fo+32(%rsp)
    .endm

    .macro STAR qo, uo, bd
    movsd \qo+8(%rsp), %xmm0
    movapd \bd, %xmm1
    subsd %xmm0, %xmm1
    movapd \bd, %xmm2
    subsd %xmm10, %xmm2
    movsd \qo+0(%rsp), %xmm3
    mulsd %xmm1, %xmm3
    divsd %xmm2, %xmm3
    movsd %xmm3, US+0(%rsp)
    movsd \uo+16(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    divsd %xmm2, %xmm4
    movsd %xmm4, US+16(%rsp)
    movsd \uo+24(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    divsd %xmm2, %xmm4
    movsd %xmm4, US+24(%rsp)
    movapd %xmm3, %xmm4
    mulsd %xmm10, %xmm4
    movsd %xmm4, US+8(%rsp)
    movsd \uo+32(%rsp), %xmm4
    mulsd %xmm1, %xmm4
    movapd %xmm11, %xmm5
    mulsd %xmm10, %xmm5
    addsd %xmm5, %xmm4
    movsd \qo+32(%rsp), %xmm5
    mulsd %xmm0, %xmm5
    subsd %xmm5, %xmm4
    divsd %xmm2, %xmm4
    movsd %xmm4, US+32(%rsp)
    .endm

    .macro UPD fo, uo, bd
    .irp k,0,8,16,24,32
    movsd US+\k(%rsp), %xmm0
    subsd \uo+\k(%rsp), %xmm0
    mulsd \bd, %xmm0
    addsd \fo+\k(%rsp), %xmm0
    movsd %xmm0, \k(%rbx)
    .endr
    .endm

    .macro COPYF fo
    .irp k,0,8,16,24,32
    movsd \fo+\k(%rsp), %xmm0
    movsd %xmm0, \k(%rbx)
    .endr
    .endm

ni_faceflux:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $424, %rsp
    movsd %xmm0, S_TINY(%rsp)
    movsd %xmm1, S_SD(%rsp)
    movsd %xmm2, S_SP(%rsp)
    movsd %xmm3, S_CV(%rsp)
    movsd C13(%rip), %xmm0
    divsd C12(%rip), %xmm0
    movsd %xmm0, S_K(%rsp)
    mov %rdi, %r13
    mov %rsi, %r14
    mov %rdx, %r15
    mov %rcx, %rbp
    lea -40(%r8), %rbx
    mov $-1, %r12

.Lloop:
    cmp %r13, %r12
    jg .Ldone
    lea 3(%r12), %rax
    imul $56, %rax, %rax
    lea (%r14,%rax), %r10

    # flattening
    movsd 88(%r10), %xmm0
    subsd -24(%r10), %xmm0
    movsd 144(%r10), %xmm1
    subsd -80(%r10), %xmm1
    andpd ABSM(%rip), %xmm0
    andpd ABSM(%rip), %xmm1
    maxsd C1E99(%rip), %xmm1
    movapd %xmm0, %xmm2
    divsd %xmm1, %xmm2
    movsd 40(%r10), %xmm3
    mulsd 32(%r10), %xmm3
    movapd %xmm0, %xmm4
    divsd %xmm3, %xmm4
    movsd C085(%rip), %xmm5
    subsd %xmm2, %xmm5
    divsd C010(%rip), %xmm5
    minsd C1(%rip), %xmm5
    maxsd CZ(%rip), %xmm5
    movsd C1(%rip), %xmm6
    movsd 8(%r10), %xmm7
    ucomisd 64(%r10), %xmm7
    jbe 2f
    movsd C075(%rip), %xmm0
    subsd %xmm4, %xmm0
    divsd C050(%rip), %xmm0
    minsd C1(%rip), %xmm0
    movapd %xmm5, %xmm6
    maxsd %xmm0, %xmm6
2:
    minsd C1(%rip), %xmm6
    movsd %xmm6, S_F(%rsp)
    movsd C1(%rip), %xmm0
    subsd %xmm6, %xmm0
    movsd %xmm0, S_OMF(%rsp)

    xor %r11d, %r11d
.Lrec:
    movsd -112(%r10,%r11), %xmm0
    movsd -56(%r10,%r11), %xmm1
    movsd (%r10,%r11), %xmm2
    movsd 56(%r10,%r11), %xmm3
    movsd 112(%r10,%r11), %xmm4
    # b1
    movapd %xmm0, %xmm5
    movapd %xmm1, %xmm8
    mulsd C2(%rip), %xmm8
    subsd %xmm8, %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm5, %xmm5
    mulsd S_K(%rsp), %xmm5
    movapd %xmm0, %xmm8
    movapd %xmm1, %xmm9
    mulsd C4(%rip), %xmm9
    subsd %xmm9, %xmm8
    movapd %xmm2, %xmm9
    mulsd C3(%rip), %xmm9
    addsd %xmm9, %xmm8
    mulsd %xmm8, %xmm8
    mulsd C025(%rip), %xmm8
    addsd %xmm8, %xmm5
    # b2
    movapd %xmm1, %xmm6
    movapd %xmm2, %xmm8
    mulsd C2(%rip), %xmm8
    subsd %xmm8, %xmm6
    addsd %xmm3, %xmm6
    mulsd %xmm6, %xmm6
    mulsd S_K(%rsp), %xmm6
    movapd %xmm1, %xmm8
    subsd %xmm3, %xmm8
    mulsd %xmm8, %xmm8
    mulsd C025(%rip), %xmm8
    addsd %xmm8, %xmm6
    # b3
    movapd %xmm2, %xmm7
    movapd %xmm3, %xmm8
    mulsd C2(%rip), %xmm8
    subsd %xmm8, %xmm7
    addsd %xmm4, %xmm7
    mulsd %xmm7, %xmm7
    mulsd S_K(%rsp), %xmm7
    movapd %xmm2, %xmm8
    mulsd C3(%rip), %xmm8
    movapd %xmm3, %xmm9
    mulsd C4(%rip), %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm4, %xmm8
    mulsd %xmm8, %xmm8
    mulsd C025(%rip), %xmm8
    addsd %xmm8, %xmm7
    # tau
    movapd %xmm5, %xmm8
    subsd %xmm7, %xmm8
    andpd ABSM(%rip), %xmm8
    .irp r,5,6,7
    movapd %xmm\r, %xmm9
    addsd C1E36(%rip), %xmm9
    movapd %xmm8, %xmm10
    divsd %xmm9, %xmm10
    movsd C1(%rip), %xmm\r
    addsd %xmm10, %xmm\r
    .endr
    # up weights
    movsd C01(%rip), %xmm8
    mulsd %xmm5, %xmm8
    movsd C06(%rip), %xmm9
    mulsd %xmm6, %xmm9
    movsd C03(%rip), %xmm10
    mulsd %xmm7, %xmm10
    movapd %xmm8, %xmm11
    addsd %xmm9, %xmm11
    addsd %xmm10, %xmm11
    # cp1
    movapd %xmm0, %xmm12
    mulsd C2(%rip), %xmm12
    movapd %xmm1, %xmm13
    mulsd C7(%rip), %xmm13
    subsd %xmm13, %xmm12
    movapd %xmm2, %xmm13
    mulsd C11(%rip), %xmm13
    addsd %xmm13, %xmm12
    divsd C6(%rip), %xmm12
    movapd %xmm8, %xmm14
    divsd %xmm11, %xmm14
    mulsd %xmm12, %xmm14
    # cp2
    movapd %xmm2, %xmm12
    mulsd C5(%rip), %xmm12
    subsd %xmm1, %xmm12
    movapd %xmm3, %xmm13
    mulsd C2(%rip), %xmm13
    addsd %xmm13, %xmm12
    divsd C6(%rip), %xmm12
    movapd %xmm9, %xmm15
    divsd %xmm11, %xmm15
    mulsd %xmm12, %xmm15
    addsd %xmm15, %xmm14
    # cp3
    movapd %xmm2, %xmm12
    mulsd C2(%rip), %xmm12
    movapd %xmm3, %xmm13
    mulsd C5(%rip), %xmm13
    addsd %xmm13, %xmm12
    subsd %xmm4, %xmm12
    divsd C6(%rip), %xmm12
    movapd %xmm10, %xmm15
    divsd %xmm11, %xmm15
    mulsd %xmm12, %xmm15
    addsd %xmm15, %xmm14
    # um weights
    movsd C03(%rip), %xmm8
    mulsd %xmm5, %xmm8
    movsd C06(%rip), %xmm9
    mulsd %xmm6, %xmm9
    movsd C01(%rip), %xmm10
    mulsd %xmm7, %xmm10
    movapd %xmm8, %xmm11
    addsd %xmm9, %xmm11
    addsd %xmm10, %xmm11
    # cm1
    movapd %xmm1, %xmm12
    mulsd C5(%rip), %xmm12
    subsd %xmm0, %xmm12
    movapd %xmm2, %xmm13
    mulsd C2(%rip), %xmm13
    addsd %xmm13, %xmm12
    divsd C6(%rip), %xmm12
    movapd %xmm8, %xmm5
    divsd %xmm11, %xmm5
    mulsd %xmm12, %xmm5
    # cm2
    movapd %xmm1, %xmm12
    mulsd C2(%rip), %xmm12
    movapd %xmm2, %xmm13
    mulsd C5(%rip), %xmm13
    addsd %xmm13, %xmm12
    subsd %xmm3, %xmm12
    divsd C6(%rip), %xmm12
    movapd %xmm9, %xmm6
    divsd %xmm11, %xmm6
    mulsd %xmm12, %xmm6
    addsd %xmm6, %xmm5
    # cm3
    movapd %xmm2, %xmm12
    mulsd C11(%rip), %xmm12
    movapd %xmm3, %xmm13
    mulsd C7(%rip), %xmm13
    subsd %xmm13, %xmm12
    movapd %xmm4, %xmm13
    mulsd C2(%rip), %xmm13
    addsd %xmm13, %xmm12
    divsd C6(%rip), %xmm12
    movapd %xmm10, %xmm6
    divsd %xmm11, %xmm6
    mulsd %xmm12, %xmm6
    addsd %xmm6, %xmm5
    # blend
    mulsd S_F(%rsp), %xmm5
    movsd S_OMF(%rsp), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm5
    mulsd S_F(%rsp), %xmm14
    movsd S_OMF(%rsp), %xmm6
    mulsd %xmm2, %xmm6
    addsd %xmm6, %xmm14
    movapd %xmm14, %xmm6
    subsd %xmm2, %xmm6
    movapd %xmm2, %xmm7
    subsd %xmm5, %xmm7
    mulsd %xmm7, %xmm6
    xorpd %xmm7, %xmm7
    ucomisd %xmm6, %xmm7
    jb 1f
    movapd %xmm2, %xmm5
    movapd %xmm2, %xmm14
1:
    movsd %xmm5, QM(%rsp,%r11)
    movsd %xmm14, QP(%rsp,%r11)
    add $8, %r11
    cmp $56, %r11
    jb .Lrec

    # clamps
    movsd QM+0(%rsp), %xmm0
    maxsd S_SD(%rsp), %xmm0
    movsd %xmm0, QM+0(%rsp)
    movsd QM+32(%rsp), %xmm0
    maxsd S_SP(%rsp), %xmm0
    movsd %xmm0, QM+32(%rsp)
    movsd QP+0(%rsp), %xmm0
    maxsd S_SD(%rsp), %xmm0
    movsd %xmm0, QP+0(%rsp)
    movsd QP+32(%rsp), %xmm0
    maxsd S_SP(%rsp), %xmm0
    movsd %xmm0, QP+32(%rsp)

    test %r12, %r12
    js .Lcopy

    # riemann(PV, QM)
    movsd PV+0(%rsp), %xmm0
    minsd QM+0(%rsp), %xmm0
    minsd PV+32(%rsp), %xmm0
    minsd QM+32(%rsp), %xmm0
    movsd S_TINY(%rsp), %xmm1
    ucomisd %xmm0, %xmm1
    ja .Lzero
    movsd PV+40(%rsp), %xmm0
    mulsd PV+32(%rsp), %xmm0
    divsd PV+0(%rsp), %xmm0
    sqrtsd %xmm0, %xmm0
    movsd QM+40(%rsp), %xmm1
    mulsd QM+32(%rsp), %xmm1
    divsd QM+0(%rsp), %xmm1
    sqrtsd %xmm1, %xmm1
    movsd PV+8(%rsp), %xmm2
    subsd %xmm0, %xmm2
    movsd QM+8(%rsp), %xmm3
    subsd %xmm1, %xmm3
    minsd %xmm3, %xmm2
    movapd %xmm2, %xmm14
    movsd PV+8(%rsp), %xmm4
    addsd %xmm0, %xmm4
    movsd QM+8(%rsp), %xmm5
    addsd %xmm1, %xmm5
    maxsd %xmm5, %xmm4
    movapd %xmm4, %xmm15
    CONS %rsp, PV, UL
    CONS %rsp, QM, UR
    PHYS PV, UL, FL
    PHYS QM, UR, FR

    xor %r9d, %r9d
    test %rbp, %rbp
    jz 1f
    mov (%r15,%r12,8), %rax
    or 8(%r15,%r12,8), %rax
    test %rax, %rax
    setnz %r9b
1:
    pxor %xmm13, %xmm13
    test %r9d, %r9d
    jz .Lgod
    ucomisd %xmm13, %xmm14
    ja .Lcopyfl
    ucomisd %xmm15, %xmm13
    ja .Lcopyfr
    .irp k,0,8,16,24,32
    movapd %xmm15, %xmm0
    mulsd FL+\k(%rsp), %xmm0
    movapd %xmm14, %xmm1
    mulsd FR+\k(%rsp), %xmm1
    subsd %xmm1, %xmm0
    movapd %xmm15, %xmm2
    mulsd %xmm14, %xmm2
    movsd UR+\k(%rsp), %xmm3
    subsd UL+\k(%rsp), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    movapd %xmm15, %xmm4
    subsd %xmm14, %xmm4
    divsd %xmm4, %xmm0
    movsd %xmm0, \k(%rbx)
    .endr
    jmp .Lrdone

.Lgod:
    ucomisd %xmm13, %xmm14
    jae .Lcopyfl
    ucomisd %xmm15, %xmm13
    ja .Lcopyfr
    movsd PV+8(%rsp), %xmm0
    movapd %xmm14, %xmm8
    subsd %xmm0, %xmm8
    mulsd PV+0(%rsp), %xmm8
    movsd QM+8(%rsp), %xmm1
    movapd %xmm15, %xmm9
    subsd %xmm1, %xmm9
    mulsd QM+0(%rsp), %xmm9
    movapd %xmm9, %xmm10
    mulsd %xmm1, %xmm10
    movapd %xmm8, %xmm2
    mulsd %xmm0, %xmm2
    subsd %xmm2, %xmm10
    addsd PV+32(%rsp), %xmm10
    subsd QM+32(%rsp), %xmm10
    movapd %xmm9, %xmm2
    subsd %xmm8, %xmm2
    divsd %xmm2, %xmm10
    movapd %xmm10, %xmm11
    subsd %xmm0, %xmm11
    mulsd %xmm8, %xmm11
    addsd PV+32(%rsp), %xmm11
    ucomisd %xmm13, %xmm10
    jae 3f
    STAR QM, UR, %xmm15
    UPD FR, UR, %xmm15
    jmp .Lrdone
3:
    STAR PV, UL, %xmm14
    UPD FL, UL, %xmm14
    jmp .Lrdone

.Lcopyfl:
    COPYF FL
    jmp .Lrdone
.Lcopyfr:
    COPYF FR
    jmp .Lrdone
.Lzero:
    xorpd %xmm0, %xmm0
    movsd %xmm0, 0(%rbx)
    movsd %xmm0, 8(%rbx)
    movsd %xmm0, 16(%rbx)
    movsd %xmm0, 24(%rbx)
    movsd %xmm0, 32(%rbx)

.Lrdone:
    pxor %xmm0, %xmm0
    ucomisd S_CV(%rsp), %xmm0
    je .Lcopy
    movsd -48(%r10), %xmm12
    subsd 8(%r10), %xmm12
    maxsd %xmm0, %xmm12
    mulsd S_CV(%rsp), %xmm12
    CONS %r10, -56, UL
    CONS %r10, 0, UR
    .irp k,0,8,16,24,32
    movsd UL+\k(%rsp), %xmm0
    subsd UR+\k(%rsp), %xmm0
    mulsd %xmm12, %xmm0
    addsd \k(%rbx), %xmm0
    movsd %xmm0, \k(%rbx)
    .endr

.Lcopy:
    .irp k,0,8,16,24,32,40,48
    movsd QP+\k(%rsp), %xmm0
    movsd %xmm0, PV+\k(%rsp)
    .endr
    add $40, %rbx
    inc %r12
    jmp .Lloop

.Ldone:
    add $424, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size ni_faceflux, .-ni_faceflux

    .section .rodata
    .align 16
ABSM:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
CZ:     .double 0.0
C05:    .double 0.5
C1:     .double 1.0
C2:     .double 2.0
C3:     .double 3.0
C4:     .double 4.0
C5:     .double 5.0
C6:     .double 6.0
C7:     .double 7.0
C11:    .double 11.0
C12:    .double 12.0
C13:    .double 13.0
C025:   .double 0.25
C01:    .double 0.1
C03:    .double 0.3
C06:    .double 0.6
C085:   .double 0.85
C010:   .double 0.10
C075:   .double 0.75
C050:   .double 0.50
C1E99:  .double 1e-99
C1E36:  .double 1e-36

    .section .note.GNU-stack,"",@progbits
