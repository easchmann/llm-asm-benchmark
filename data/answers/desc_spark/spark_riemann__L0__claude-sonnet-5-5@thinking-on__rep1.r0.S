    .text
    .globl spark_riemann
    .type spark_riemann,@function

.macro CHK reg
    ucomisd \reg, %xmm0
    jbe 1f
    ucomisd %xmm15, \reg
    ja .Lzero
1:
.endm

.macro SIDE ptr, r, u, v, w, p, uo, fo
    movapd \u, %xmm14
    mulsd %xmm14, %xmm14
    movapd \v, %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm14
    movapd \w, %xmm11
    mulsd %xmm11, %xmm11
    addsd %xmm11, %xmm14
    movsd .Lhalf(%rip), %xmm11
    mulsd \r, %xmm11
    mulsd %xmm14, %xmm11
    addsd 48(\ptr), %xmm11
    movsd %xmm11, \uo+32(%rsp)
    addsd \p, %xmm11
    mulsd \u, %xmm11
    movsd %xmm11, \fo+32(%rsp)
    movsd \r, \uo(%rsp)
    movapd \r, %xmm14
    mulsd \u, %xmm14
    movsd %xmm14, \uo+8(%rsp)
    movsd %xmm14, \fo(%rsp)
    movapd \r, %xmm11
    mulsd \v, %xmm11
    movsd %xmm11, \uo+16(%rsp)
    movapd \r, %xmm11
    mulsd \w, %xmm11
    movsd %xmm11, \uo+24(%rsp)
    movapd %xmm14, %xmm11
    mulsd \v, %xmm11
    movsd %xmm11, \fo+16(%rsp)
    movapd %xmm14, %xmm11
    mulsd \w, %xmm11
    movsd %xmm11, \fo+24(%rsp)
    movapd %xmm14, %xmm11
    mulsd \u, %xmm11
    addsd \p, %xmm11
    movsd %xmm11, \fo+8(%rsp)
.endm

spark_riemann:
    sub $208, %rsp
    xorpd %xmm15, %xmm15
    mov %rdx, %rax
    lea 56(%rsi), %r11
    xor %r10d, %r10d
.Lloop:
    movsd (%rax), %xmm1
    movsd 8(%rax), %xmm2
    movsd 16(%rax), %xmm3
    movsd 24(%rax), %xmm4
    movsd 32(%rax), %xmm5
    movsd (%r11), %xmm6
    movsd 8(%r11), %xmm7
    movsd 16(%r11), %xmm8
    movsd 24(%r11), %xmm9
    movsd 32(%r11), %xmm10
    CHK %xmm1
    CHK %xmm6
    CHK %xmm5
    CHK %xmm10

    movsd 40(%rax), %xmm11
    mulsd %xmm5, %xmm11
    divsd %xmm1, %xmm11
    sqrtsd %xmm11, %xmm11
    movsd 40(%r11), %xmm12
    mulsd %xmm10, %xmm12
    divsd %xmm6, %xmm12
    sqrtsd %xmm12, %xmm12
    movapd %xmm2, %xmm13
    subsd %xmm11, %xmm13
    movapd %xmm7, %xmm14
    subsd %xmm12, %xmm14
    minsd %xmm14, %xmm13
    addsd %xmm2, %xmm11
    addsd %xmm7, %xmm12
    maxsd %xmm11, %xmm12

    SIDE %rax, %xmm1, %xmm2, %xmm3, %xmm4, %xmm5, 0, 80
    SIDE %r11, %xmm6, %xmm7, %xmm8, %xmm9, %xmm10, 40, 120

    test %r8, %r8
    jz .Lnonhyb
    mov (%rcx), %rdx
    or 8(%rcx), %rdx
    jz .Lnonhyb
    ucomisd %xmm15, %xmm13
    ja .LcopyFL
    ucomisd %xmm12, %xmm15
    ja .LcopyFR
    movapd %xmm12, %xmm11
    mulsd %xmm13, %xmm11
    movapd %xmm12, %xmm14
    subsd %xmm13, %xmm14
    xor %edx, %edx
1:
    movapd %xmm12, %xmm8
    mulsd 80(%rsp,%rdx), %xmm8
    movapd %xmm13, %xmm9
    mulsd 120(%rsp,%rdx), %xmm9
    subsd %xmm9, %xmm8
    movsd 40(%rsp,%rdx), %xmm9
    subsd (%rsp,%rdx), %xmm9
    mulsd %xmm11, %xmm9
    addsd %xmm9, %xmm8
    divsd %xmm14, %xmm8
    movsd %xmm8, (%r9,%rdx)
    add $8, %rdx
    cmp $40, %rdx
    jb 1b
    jmp .Lnext

.Lnonhyb:
    ucomisd %xmm15, %xmm13
    jae .LcopyFL
    movapd %xmm13, %xmm3
    subsd %xmm2, %xmm3
    movapd %xmm12, %xmm4
    subsd %xmm7, %xmm4
    movsd 120(%rsp), %xmm8
    mulsd %xmm4, %xmm8
    movsd 80(%rsp), %xmm9
    mulsd %xmm3, %xmm9
    subsd %xmm9, %xmm8
    addsd %xmm5, %xmm8
    subsd %xmm10, %xmm8
    movapd %xmm6, %xmm9
    mulsd %xmm4, %xmm9
    movapd %xmm1, %xmm11
    mulsd %xmm3, %xmm11
    subsd %xmm11, %xmm9
    divsd %xmm9, %xmm8
    movapd %xmm1, %xmm11
    mulsd %xmm3, %xmm11
    movapd %xmm8, %xmm10
    subsd %xmm2, %xmm10
    mulsd %xmm11, %xmm10
    addsd %xmm5, %xmm10
    ucomisd %xmm15, %xmm8
    jae .LcaseL
    ucomisd %xmm15, %xmm12
    jae .LcaseR
    jmp .LcopyFR

.LcaseL:
    movapd %xmm13, %xmm9
    subsd %xmm8, %xmm9
    movapd %xmm5, %xmm4
    mulsd %xmm2, %xmm4
    mov %rsp, %rsi
    lea 80(%rsp), %rdx
    jmp .Lcommon
.LcaseR:
    movapd %xmm12, %xmm9
    subsd %xmm8, %xmm9
    movapd %xmm4, %xmm3
    movsd 32(%r11), %xmm4
    mulsd %xmm7, %xmm4
    movapd %xmm12, %xmm13
    lea 40(%rsp), %rsi
    lea 120(%rsp), %rdx
.Lcommon:
    movsd (%rsi), %xmm11
    mulsd %xmm3, %xmm11
    divsd %xmm9, %xmm11
    movsd %xmm11, 160(%rsp)
    mulsd %xmm8, %xmm11
    movsd %xmm11, 168(%rsp)
    movsd 16(%rsi), %xmm11
    mulsd %xmm3, %xmm11
    divsd %xmm9, %xmm11
    movsd %xmm11, 176(%rsp)
    movsd 24(%rsi), %xmm11
    mulsd %xmm3, %xmm11
    divsd %xmm9, %xmm11
    movsd %xmm11, 184(%rsp)
    movsd 32(%rsi), %xmm11
    mulsd %xmm3, %xmm11
    divsd %xmm9, %xmm11
    movapd %xmm10, %xmm14
    mulsd %xmm8, %xmm14
    subsd %xmm4, %xmm14
    divsd %xmm9, %xmm14
    addsd %xmm14, %xmm11
    movsd %xmm11, 192(%rsp)
    .irp o,0,8,16,24,32
    movsd 160+\o(%rsp), %xmm11
    subsd \o(%rsi), %xmm11
    mulsd %xmm13, %xmm11
    addsd \o(%rdx), %xmm11
    movsd %xmm11, \o(%r9)
    .endr
    jmp .Lnext

.LcopyFL:
    lea 80(%rsp), %rsi
    jmp .Lcopy
.LcopyFR:
    lea 120(%rsp), %rsi
.Lcopy:
    .irp o,0,8,16,24,32
    movsd \o(%rsi), %xmm11
    movsd %xmm11, \o(%r9)
    .endr
    jmp .Lnext

.Lzero:
    .irp o,0,8,16,24,32
    movsd %xmm15, \o(%r9)
    .endr
.Lnext:
    add $56, %rax
    add $56, %r11
    add $40, %r9
    add $8, %rcx
    inc %r10
    cmp %rdi, %r10
    jle .Lloop
    add $208, %rsp
    ret

    .size spark_riemann, .-spark_riemann

    .section .rodata
    .align 8
.Lhalf:
    .double 0.5
    .section .note.GNU-stack,"",@progbits
