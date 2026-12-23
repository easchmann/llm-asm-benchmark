.section .rodata
.align 16
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
const_1e99:
    .double 1e-99
const_1_0:
    .double 1.0
const_0_0:
    .double 0.0
const_085:
    .double 0.85
const_denom1:
    .double 0.10
const_075:
    .double 0.75
const_denom2:
    .double 0.50

.text
.globl spark_flattening
.type spark_flattening,@function

spark_flattening:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    mov %rdi, %r12      # n
    mov %rsi, %r13      # q
    mov %rdx, %r14      # flat

    test %r12, %r12
    jle .Ldone

    mov $-1, %r15
    call compute_f_wrap
    movsd %xmm0, %xmm8

    mov $0, %r15
    call compute_f_wrap
    movsd %xmm0, %xmm9

    mov $1, %r15
    call compute_f_wrap
    movsd %xmm0, %xmm10

    xor %rbp, %rbp

.Lloop:
    movsd %xmm8, %xmm1
    minsd %xmm9, %xmm1
    minsd %xmm10, %xmm1
    movsd %xmm1, (%r14, %rbp, 8)

    inc %rbp
    cmp %r12, %rbp
    jge .Ldone

    movsd %xmm9, %xmm8
    movsd %xmm10, %xmm9

    lea 1(%rbp), %r15
    call compute_f_wrap
    movsd %xmm0, %xmm10

    jmp .Lloop

.Ldone:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

compute_f_wrap:
    push %rax
    push %rcx
    push %rdx
    push %rsi
    push %rdi
    push %r8
    push %r9
    push %r10
    push %r11
    push %r15
    call compute_f
    pop %r15
    pop %r11
    pop %r10
    pop %r9
    pop %r8
    pop %rdi
    pop %rsi
    pop %rdx
    pop %rcx
    pop %rax
    ret

compute_f:
    lea 3(%r15), %rax
    imul $56, %rax
    add %r13, %rax

    movsd 32(%rax), %xmm0
    movsd 40(%rax), %xmm7

    movsd 88(%rax), %xmm1
    movsd -24(%rax), %xmm2
    movsd 144(%rax), %xmm3
    movsd -80(%rax), %xmm4

    movsd %xmm1, %xmm5
    subsd %xmm2, %xmm5
    movsd abs_mask(%rip), %xmm6
    andpd %xmm6, %xmm5

    movsd %xmm3, %xmm1
    subsd %xmm4, %xmm1
    andpd %xmm6, %xmm1

    movsd const_1e99(%rip), %xmm2
    maxsd %xmm2, %xmm1

    movsd %xmm5, %xmm2
    divsd %xmm1, %xmm2

    movsd %xmm7, %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm5, %xmm4
    divsd %xmm3, %xmm4

    movsd const_085(%rip), %xmm3
    subsd %xmm2, %xmm3
    movsd const_denom1(%rip), %xmm5
    divsd %xmm5, %xmm3
    movsd const_0_0(%rip), %xmm5
    maxsd %xmm5, %xmm3
    movsd const_1_0(%rip), %xmm5
    minsd %xmm5, %xmm3

    movsd 64(%rax), %xmm0
    movsd -48(%rax), %xmm1
    ucomisd %xmm1, %xmm0
    jb .Luse_z

    movsd const_1_0(%rip), %xmm0
    ret

.Luse_z:
    movsd const_075(%rip), %xmm1
    subsd %xmm4, %xmm1
    movsd const_denom2(%rip), %xmm2
    divsd %xmm2, %xmm1
    movsd const_0_0(%rip), %xmm2
    maxsd %xmm2, %xmm1
    movsd const_1_0(%rip), %xmm2
    minsd %xmm2, %xmm1

    maxsd %xmm1, %xmm3
    movsd %xmm3, %xmm0
    ret
