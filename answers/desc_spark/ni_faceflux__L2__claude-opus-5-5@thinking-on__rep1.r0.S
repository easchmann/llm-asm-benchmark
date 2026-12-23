    .section .rodata
    .align 16
ABSM:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
ONE:    .quad 0x3FF0000000000000
HALF:   .quad 0x3FE0000000000000
QUART:  .quad 0x3FD0000000000000
THREE:  .quad 0x4008000000000000
FOUR:   .quad 0x4010000000000000
C13:    .quad 0x3FD5555555555555
C16:    .quad 0x3FC5555555555555
NC16:   .quad 0xBFC5555555555555
C56:    .quad 0x3FEAAAAAAAAAAAAB
C76:    .quad 0x3FF2AAAAAAAAAAAB
C116:   .quad 0x3FFD555555555555
C1312:  .quad 0x3FF1555555555555
G01:    .quad 0x3FB999999999999A
G03:    .quad 0x3FD3333333333333
G06:    .quad 0x3FE3333333333333
C085:   .quad 0x3FEB333333333333
C075:   .quad 0x3FE8000000000000
C025:   .quad 0x3FD0000000000000
ETA:    .double 1e-99
EPS36:  .double 1e-36

    .text

.macro TINYCHK off
    movsd \off(%rsp),%xmm0
    ucomisd %xmm15,%xmm0
    jbe 1f
    movsd (%rsp),%xmm1
    ucomisd %xmm0,%xmm1
    ja .Lzero
1:
.endm

.macro STATE V,U,F
    movsd \V(%rsp),%xmm0
    movsd \V+8(%rsp),%xmm1
    movsd \V+16(%rsp),%xmm2
    movsd \V+24(%rsp),%xmm3
    movsd %xmm0,\U(%rsp)
    movapd %xmm0,%xmm4
    mulsd %xmm1,%xmm4
    movsd %xmm4,\U+8(%rsp)
    movsd %xmm4,\F(%rsp)
    movapd %xmm0,%xmm5
    mulsd %xmm2,%xmm5
    movsd %xmm5,\U+16(%rsp)
    movapd %xmm0,%xmm5
    mulsd %xmm3,%xmm5
    movsd %xmm5,\U+24(%rsp)
    movapd %xmm1,%xmm5
    mulsd %xmm1,%xmm5
    movapd %xmm2,%xmm6
    mulsd %xmm2,%xmm6
    addsd %xmm6,%xmm5
    movapd %xmm3,%xmm6
    mulsd %xmm3,%xmm6
    addsd %xmm6,%xmm5
    movsd HALF(%rip),%xmm6
    mulsd %xmm0,%xmm6
    mulsd %xmm6,%xmm5
    addsd \V+48(%rsp),%xmm5
    movsd %xmm5,\U+32(%rsp)
    movapd %xmm4,%xmm6
    mulsd %xmm1,%xmm6
    addsd \V+32(%rsp),%xmm6
    movsd %xmm6,\F+8(%rsp)
    movapd %xmm4,%xmm6
    mulsd %xmm2,%xmm6
    movsd %xmm6,\F+16(%rsp)
    movapd %xmm4,%xmm6
    mulsd %xmm3,%xmm6
    movsd %xmm6,\F+24(%rsp)
    addsd \V+32(%rsp),%xmm5
    mulsd %xmm1,%xmm5
    movsd %xmm5,\F+32(%rsp)
.endm

.macro HSIDE V,U,F,S,N
    movsd \S(%rsp),%xmm7
    movapd %xmm7,%xmm8
    subsd 656(%rsp),%xmm8
    movsd \N(%rsp),%xmm9
    movsd \V(%rsp),%xmm0
    mulsd %xmm9,%xmm0
    divsd %xmm8,%xmm0
    movapd %xmm0,%xmm1
    mulsd 656(%rsp),%xmm1
    movsd \V(%rsp),%xmm2
    mulsd \V+16(%rsp),%xmm2
    mulsd %xmm9,%xmm2
    divsd %xmm8,%xmm2
    movsd \V(%rsp),%xmm3
    mulsd \V+24(%rsp),%xmm3
    mulsd %xmm9,%xmm3
    divsd %xmm8,%xmm3
    movsd \U+32(%rsp),%xmm4
    mulsd %xmm9,%xmm4
    movsd 664(%rsp),%xmm5
    mulsd 656(%rsp),%xmm5
    addsd %xmm5,%xmm4
    movsd \V+32(%rsp),%xmm5
    mulsd \V+8(%rsp),%xmm5
    subsd %xmm5,%xmm4
    divsd %xmm8,%xmm4
    subsd \U(%rsp),%xmm0
    mulsd %xmm7,%xmm0
    addsd \F(%rsp),%xmm0
    movsd %xmm0,576(%rsp)
    subsd \U+8(%rsp),%xmm1
    mulsd %xmm7,%xmm1
    addsd \F+8(%rsp),%xmm1
    movsd %xmm1,584(%rsp)
    subsd \U+16(%rsp),%xmm2
    mulsd %xmm7,%xmm2
    addsd \F+16(%rsp),%xmm2
    movsd %xmm2,592(%rsp)
    subsd \U+24(%rsp),%xmm3
    mulsd %xmm7,%xmm3
    addsd \F+24(%rsp),%xmm3
    movsd %xmm3,600(%rsp)
    subsd \U+32(%rsp),%xmm4
    mulsd %xmm7,%xmm4
    addsd \F+32(%rsp),%xmm4
    movsd %xmm4,608(%rsp)
.endm

.macro WST off,W
    movsd \off(%r13),%xmm0
    movsd \off+8(%r13),%xmm1
    movsd \off+16(%r13),%xmm2
    movsd \off+24(%r13),%xmm3
    movsd %xmm0,\W(%rsp)
    movapd %xmm0,%xmm4
    mulsd %xmm1,%xmm4
    movsd %xmm4,\W+8(%rsp)
    movapd %xmm0,%xmm4
    mulsd %xmm2,%xmm4
    movsd %xmm4,\W+16(%rsp)
    movapd %xmm0,%xmm4
    mulsd %xmm3,%xmm4
    movsd %xmm4,\W+24(%rsp)
    mulsd %xmm1,%xmm1
    mulsd %xmm2,%xmm2
    mulsd %xmm3,%xmm3
    addsd %xmm2,%xmm1
    addsd %xmm3,%xmm1
    movsd HALF(%rip),%xmm5
    mulsd %xmm0,%xmm5
    mulsd %xmm5,%xmm1
    addsd \off+48(%r13),%xmm1
    movsd %xmm1,\W+32(%rsp)
.endm

    .globl ni_faceflux
    .type ni_faceflux,@function
ni_faceflux:
    push %r12
    push %r13
    push %r14
    push %r15
    sub $840,%rsp
    movsd %xmm0,0(%rsp)
    movsd %xmm1,8(%rsp)
    movsd %xmm2,16(%rsp)
    movsd %xmm3,24(%rsp)
    mov $-1,%r12
    lea 112(%rsi),%r13
    mov %r8,%r9

.Lcell:
    # ---- flattening ----
    movsd 88(%r13),%xmm0
    subsd -24(%r13),%xmm0
    andpd ABSM(%rip),%xmm0
    movsd 144(%r13),%xmm1
    subsd -80(%r13),%xmm1
    andpd ABSM(%rip),%xmm1
    movsd ETA(%rip),%xmm2
    maxsd %xmm1,%xmm2
    movapd %xmm0,%xmm3
    divsd %xmm2,%xmm3
    movsd 40(%r13),%xmm4
    mulsd 32(%r13),%xmm4
    movapd %xmm0,%xmm5
    divsd %xmm4,%xmm5
    movsd ONE(%rip),%xmm15
    movsd 8(%r13),%xmm6
    ucomisd 64(%r13),%xmm6
    jbe .Lnoflat
    movsd C085(%rip),%xmm6
    subsd %xmm3,%xmm6
    movsd C085(%rip),%xmm7
    subsd C075(%rip),%xmm7
    divsd %xmm7,%xmm6
    minsd %xmm15,%xmm6
    xorpd %xmm7,%xmm7
    maxsd %xmm7,%xmm6
    movsd C075(%rip),%xmm8
    subsd %xmm5,%xmm8
    movsd C075(%rip),%xmm9
    subsd C025(%rip),%xmm9
    divsd %xmm9,%xmm8
    minsd %xmm15,%xmm8
    maxsd %xmm8,%xmm6
    jmp .Lfdone
.Lnoflat:
    movapd %xmm15,%xmm6
.Lfdone:
    movsd %xmm6,32(%rsp)
    movapd %xmm15,%xmm7
    subsd %xmm6,%xmm7
    movsd %xmm7,40(%rsp)

    xor %r15,%r15
.Lvar:
    lea (%r13,%r15,8),%r14
    movsd -112(%r14),%xmm0
    movsd -56(%r14),%xmm1
    movsd (%r14),%xmm2
    movsd 56(%r14),%xmm3
    movsd 112(%r14),%xmm4
    # beta1
    movapd %xmm1,%xmm8
    addsd %xmm1,%xmm8
    movapd %xmm0,%xmm5
    subsd %xmm8,%xmm5
    addsd %xmm2,%xmm5
    mulsd %xmm5,%xmm5
    mulsd C1312(%rip),%xmm5
    movapd %xmm1,%xmm8
    mulsd FOUR(%rip),%xmm8
    movapd %xmm0,%xmm9
    subsd %xmm8,%xmm9
    movapd %xmm2,%xmm8
    mulsd THREE(%rip),%xmm8
    addsd %xmm8,%xmm9
    mulsd %xmm9,%xmm9
    mulsd QUART(%rip),%xmm9
    addsd %xmm9,%xmm5
    # beta2
    movapd %xmm2,%xmm8
    addsd %xmm2,%xmm8
    movapd %xmm1,%xmm6
    subsd %xmm8,%xmm6
    addsd %xmm3,%xmm6
    mulsd %xmm6,%xmm6
    mulsd C1312(%rip),%xmm6
    movapd %xmm1,%xmm9
    subsd %xmm3,%xmm9
    mulsd %xmm9,%xmm9
    mulsd QUART(%rip),%xmm9
    addsd %xmm9,%xmm6
    # beta3
    movapd %xmm3,%xmm8
    addsd %xmm3,%xmm8
    movapd %xmm2,%xmm7
    subsd %xmm8,%xmm7
    addsd %xmm4,%xmm7
    mulsd %xmm7,%xmm7
    mulsd C1312(%rip),%xmm7
    movapd %xmm2,%xmm9
    mulsd THREE(%rip),%xmm9
    movapd %xmm3,%xmm8
    mulsd FOUR(%rip),%xmm8
    subsd %xmm8,%xmm9
    addsd %xmm4,%xmm9
    mulsd %xmm9,%xmm9
    mulsd QUART(%rip),%xmm9
    addsd %xmm9,%xmm7
    # tau5
    movapd %xmm5,%xmm8
    subsd %xmm7,%xmm8
    andpd ABSM(%rip),%xmm8
    # r_k = 1 + tau5/(beta_k+1e-36)
    addsd EPS36(%rip),%xmm5
    movapd %xmm8,%xmm9
    divsd %xmm5,%xmm9
    addsd ONE(%rip),%xmm9
    movapd %xmm9,%xmm5
    addsd EPS36(%rip),%xmm6
    movapd %xmm8,%xmm9
    divsd %xmm6,%xmm9
    addsd ONE(%rip),%xmm9
    movapd %xmm9,%xmm6
    addsd EPS36(%rip),%xmm7
    movapd %xmm8,%xmm9
    divsd %xmm7,%xmm9
    addsd ONE(%rip),%xmm9
    movapd %xmm9,%xmm7
    # P1,P2,P3
    movapd %xmm0,%xmm9
    mulsd C13(%rip),%xmm9
    movapd %xmm1,%xmm12
    mulsd C76(%rip),%xmm12
    subsd %xmm12,%xmm9
    movapd %xmm2,%xmm12
    mulsd C116(%rip),%xmm12
    addsd %xmm12,%xmm9
    movapd %xmm1,%xmm10
    mulsd NC16(%rip),%xmm10
    movapd %xmm2,%xmm12
    mulsd C56(%rip),%xmm12
    addsd %xmm12,%xmm10
    movapd %xmm3,%xmm12
    mulsd C13(%rip),%xmm12
    addsd %xmm12,%xmm10
    movapd %xmm2,%xmm11
    mulsd C13(%rip),%xmm11
    movapd %xmm3,%xmm12
    mulsd C56(%rip),%xmm12
    addsd %xmm12,%xmm11
    movapd %xmm4,%xmm12
    mulsd C16(%rip),%xmm12
    subsd %xmm12,%xmm11
    # plus weights
    movsd G01(%rip),%xmm12
    mulsd %xmm5,%xmm12
    movsd G06(%rip),%xmm13
    mulsd %xmm6,%xmm13
    movsd G03(%rip),%xmm14
    mulsd %xmm7,%xmm14
    movapd %xmm12,%xmm15
    addsd %xmm13,%xmm15
    addsd %xmm14,%xmm15
    divsd %xmm15,%xmm12
    divsd %xmm15,%xmm13
    divsd %xmm15,%xmm14
    mulsd %xmm9,%xmm12
    mulsd %xmm10,%xmm13
    mulsd %xmm11,%xmm14
    addsd %xmm13,%xmm12
    addsd %xmm14,%xmm12
    mulsd 32(%rsp),%xmm12
    movsd 40(%rsp),%xmm13
    mulsd %xmm2,%xmm13
    addsd %xmm13,%xmm12
    # M1,M2,M3
    movapd %xmm0,%xmm9
    mulsd NC16(%rip),%xmm9
    movapd %xmm1,%xmm13
    mulsd C56(%rip),%xmm13
    addsd %xmm13,%xmm9
    movapd %xmm2,%xmm13
    mulsd C13(%rip),%xmm13
    addsd %xmm13,%xmm9
    movapd %xmm1,%xmm10
    mulsd C13(%rip),%xmm10
    movapd %xmm2,%xmm13
    mulsd C56(%rip),%xmm13
    addsd %xmm13,%xmm10
    movapd %xmm3,%xmm13
    mulsd C16(%rip),%xmm13
    subsd %xmm13,%xmm10
    movapd %xmm2,%xmm11
    mulsd C116(%rip),%xmm11
    movapd %xmm3,%xmm13
    mulsd C76(%rip),%xmm13
    subsd %xmm13,%xmm11
    movapd %xmm4,%xmm13
    mulsd C13(%rip),%xmm13
    addsd %xmm13,%xmm11
    # minus weights
    movsd G03(%rip),%xmm13
    mulsd %xmm5,%xmm13
    movsd G06(%rip),%xmm14
    mulsd %xmm6,%xmm14
    movsd G01(%rip),%xmm15
    mulsd %xmm7,%xmm15
    movapd %xmm13,%xmm0
    addsd %xmm14,%xmm0
    addsd %xmm15,%xmm0
    divsd %xmm0,%xmm13
    divsd %xmm0,%xmm14
    divsd %xmm0,%xmm15
    mulsd %xmm9,%xmm13
    mulsd %xmm10,%xmm14
    mulsd %xmm11,%xmm15
    addsd %xmm14,%xmm13
    addsd %xmm15,%xmm13
    mulsd 32(%rsp),%xmm13
    movsd 40(%rsp),%xmm14
    mulsd %xmm2,%xmm14
    addsd %xmm14,%xmm13
    # monotonicity check
    movapd %xmm12,%xmm14
    subsd %xmm2,%xmm14
    movapd %xmm2,%xmm15
    subsd %xmm13,%xmm15
    mulsd %xmm15,%xmm14
    xorpd %xmm15,%xmm15
    ucomisd %xmm14,%xmm15
    jb .Lkeep
    movapd %xmm2,%xmm12
    movapd %xmm2,%xmm13
.Lkeep:
    movsd %xmm12,128(%rsp,%r15,8)
    movsd %xmm13,192(%rsp,%r15,8)
    inc %r15
    cmp $7,%r15
    jl .Lvar

    test %r12,%r12
    js .Lcopy

    # ---- face f = r12: VL at 64, VR at 192 ----
    movsd 8(%rsp),%xmm0
    maxsd 64(%rsp),%xmm0
    movsd %xmm0,64(%rsp)
    movsd 8(%rsp),%xmm0
    maxsd 192(%rsp),%xmm0
    movsd %xmm0,192(%rsp)
    movsd 16(%rsp),%xmm0
    maxsd 96(%rsp),%xmm0
    movsd %xmm0,96(%rsp)
    movsd 16(%rsp),%xmm0
    maxsd 224(%rsp),%xmm0
    movsd %xmm0,224(%rsp)

    xorpd %xmm15,%xmm15
    TINYCHK 64
    TINYCHK 96
    TINYCHK 192
    TINYCHK 224

    STATE 64,384,480
    STATE 192,432,528

    movsd 104(%rsp),%xmm0
    mulsd 96(%rsp),%xmm0
    divsd 64(%rsp),%xmm0
    sqrtsd %xmm0,%xmm0
    movsd 232(%rsp),%xmm1
    mulsd 224(%rsp),%xmm1
    divsd 192(%rsp),%xmm1
    sqrtsd %xmm1,%xmm1
    movsd 72(%rsp),%xmm2
    subsd %xmm0,%xmm2
    movsd 200(%rsp),%xmm3
    subsd %xmm1,%xmm3
    minsd %xmm3,%xmm2
    movsd %xmm2,640(%rsp)
    movsd 72(%rsp),%xmm4
    addsd %xmm0,%xmm4
    movsd 200(%rsp),%xmm5
    addsd %xmm1,%xmm5
    maxsd %xmm5,%xmm4
    movsd %xmm4,648(%rsp)

    test %rcx,%rcx
    jz .Lhllc
    mov (%rdx,%r12,8),%rax
    or 8(%rdx,%r12,8),%rax
    jz .Lhllc

    # ---- HLL ----
    xorpd %xmm15,%xmm15
    movsd 640(%rsp),%xmm6
    movsd 648(%rsp),%xmm7
    ucomisd %xmm15,%xmm6
    ja .LuseFL
    ucomisd %xmm7,%xmm15
    ja .LuseFR
    movapd %xmm7,%xmm8
    subsd %xmm6,%xmm8
    movapd %xmm7,%xmm9
    mulsd %xmm6,%xmm9
    .irp k,0,8,16,24,32
    movsd 480+\k(%rsp),%xmm0
    mulsd %xmm7,%xmm0
    movsd 528+\k(%rsp),%xmm1
    mulsd %xmm6,%xmm1
    subsd %xmm1,%xmm0
    movsd 432+\k(%rsp),%xmm2
    subsd 384+\k(%rsp),%xmm2
    mulsd %xmm9,%xmm2
    addsd %xmm2,%xmm0
    divsd %xmm8,%xmm0
    movsd %xmm0,576+\k(%rsp)
    .endr
    jmp .Lvisc

.LuseFL:
    .irp k,0,8,16,24,32
    movsd 480+\k(%rsp),%xmm0
    movsd %xmm0,576+\k(%rsp)
    .endr
    jmp .Lvisc

.LuseFR:
    .irp k,0,8,16,24,32
    movsd 528+\k(%rsp),%xmm0
    movsd %xmm0,576+\k(%rsp)
    .endr
    jmp .Lvisc

    # ---- HLLC ----
.Lhllc:
    movsd 640(%rsp),%xmm6
    subsd 72(%rsp),%xmm6
    movsd %xmm6,672(%rsp)
    movsd 648(%rsp),%xmm7
    subsd 200(%rsp),%xmm7
    movsd %xmm7,680(%rsp)
    movsd 192(%rsp),%xmm0
    mulsd 200(%rsp),%xmm0
    mulsd %xmm7,%xmm0
    movsd 64(%rsp),%xmm1
    mulsd 72(%rsp),%xmm1
    mulsd %xmm6,%xmm1
    subsd %xmm1,%xmm0
    addsd 96(%rsp),%xmm0
    subsd 224(%rsp),%xmm0
    movsd 192(%rsp),%xmm2
    mulsd %xmm7,%xmm2
    movsd 64(%rsp),%xmm3
    mulsd %xmm6,%xmm3
    subsd %xmm3,%xmm2
    divsd %xmm2,%xmm0
    movsd %xmm0,656(%rsp)
    movapd %xmm0,%xmm4
    subsd 72(%rsp),%xmm4
    movsd 64(%rsp),%xmm5
    mulsd %xmm6,%xmm5
    mulsd %xmm4,%xmm5
    addsd 96(%rsp),%xmm5
    movsd %xmm5,664(%rsp)
    xorpd %xmm15,%xmm15
    movsd 640(%rsp),%xmm1
    ucomisd %xmm15,%xmm1
    jae .LuseFL
    ucomisd %xmm15,%xmm0
    jae .LstarL
    movsd 648(%rsp),%xmm1
    ucomisd %xmm15,%xmm1
    jae .LstarR
    jmp .LuseFR
.LstarL:
    HSIDE 64,384,480,640,672
    jmp .Lvisc
.LstarR:
    HSIDE 192,432,528,648,680
    jmp .Lvisc

.Lzero:
    xorpd %xmm0,%xmm0
    movsd %xmm0,576(%rsp)
    movsd %xmm0,584(%rsp)
    movsd %xmm0,592(%rsp)
    movsd %xmm0,600(%rsp)
    movsd %xmm0,608(%rsp)

    # ---- artificial viscosity ----
.Lvisc:
    movsd -48(%r13),%xmm6
    subsd 8(%r13),%xmm6
    xorpd %xmm7,%xmm7
    maxsd %xmm7,%xmm6
    mulsd 24(%rsp),%xmm6
    WST -56,704
    WST 0,752
    .irp k,0,8,16,24,32
    movsd 704+\k(%rsp),%xmm0
    subsd 752+\k(%rsp),%xmm0
    mulsd %xmm6,%xmm0
    addsd 576+\k(%rsp),%xmm0
    movsd %xmm0,\k(%r9)
    .endr
    add $40,%r9

.Lcopy:
    .irp k,0,8,16,24,32,40,48
    movsd 128+\k(%rsp),%xmm0
    movsd %xmm0,64+\k(%rsp)
    .endr
    inc %r12
    add $56,%r13
    cmp %rdi,%r12
    jle .Lcell

    add $840,%rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    ret
    .size ni_faceflux,.-ni_faceflux
    .section .note.GNU-stack,"",@progbits
