    .text
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
    // rdi = n, rsi = q, rdx = flat
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r15          // r15 = n
    movq %rsi, %r12          // r12 = q
    movq %rdx, %r13          // r13 = flat

    // constants
    movsd .LC0(%rip), %xmm14   // 1e-99
    movsd .LC1(%rip), %xmm13   // 0.85
    movsd .LC2(%rip), %xmm12   // 0.75
    movsd .LC4(%rip), %xmm10   // 1.0
    movsd .LC5(%rip), %xmm8    // 0.1
    movsd .LC6(%rip), %xmm9    // 0.5

    xorl %ebx, %ebx

.Lloop_i:
    cmpq %r15, %rbx
    jge .Ldone

    movsd %xmm10, %xmm15       // m = 1.0

    // ---- j = i-1 ----
    movq %rbx, %r8
    subq $1, %r8
    imulq $56, %r8, %rcx
    addq $168, %rcx
    leaq (%r12,%rcx), %rax

    movsd -112(%rax), %xmm0
    movsd 112(%rax), %xmm1
    subsd %xmm0, %xmm1
    andpd .LC7(%rip), %xmm1    // d2

    movsd -56(%rax), %xmm0
    movsd 56(%rax), %xmm2
    subsd %xmm0, %xmm2
    andpd .LC7(%rip), %xmm2    // d1

    maxsd %xmm14, %xmm1
    movsd %xmm2, %xmm0
    divsd %xmm1, %xmm0         // beta

    movsd 40(%rax), %xmm3      // gamma
    movsd 32(%rax), %xmm4      // p
    mulsd %xmm4, %xmm3
    movsd %xmm2, %xmm5
    divsd %xmm3, %xmm5         // z

    movsd %xmm13, %xmm6
    subsd %xmm0, %xmm6
    divsd %xmm8, %xmm6
    maxsd %xmm14, %xmm6
    minsd %xmm10, %xmm6

    movsd -48(%rax), %xmm0     // u[j-1]
    movsd 64(%rax), %xmm1      // u[j+1]
    comisd %xmm0, %xmm1
    jb .Luj1_less
    movsd %xmm10, %xmm6
    jmp .Lapply_j1

.Luj1_less:
    movsd %xmm12, %xmm0
    subsd %xmm5, %xmm0
    divsd %xmm9, %xmm0
    maxsd %xmm14, %xmm0
    minsd %xmm10, %xmm0
    maxsd %xmm6, %xmm0
    movsd %xmm0, %xmm6

.Lapply_j1:
    minsd %xmm6, %xmm15

    // ---- j = i ----
    movq %rbx, %r8
    imulq $56, %r8, %rcx
    addq $168, %rcx
    leaq (%r12,%rcx), %rax

    movsd -112(%rax), %xmm0
    movsd 112(%rax), %xmm1
    subsd %xmm0, %xmm1
    andpd .LC7(%rip), %xmm1

    movsd -56(%rax), %xmm0
    movsd 56(%rax), %xmm2
    subsd %xmm0, %xmm2
    andpd .LC7(%rip), %xmm2

    maxsd %xmm14, %xmm1
    movsd %xmm2, %xmm0
    divsd %xmm1, %xmm0

    movsd 40(%rax), %xmm3
    movsd 32(%rax), %xmm4
    mulsd %xmm4, %xmm3
    movsd %xmm2, %xmm5
    divsd %xmm3, %xmm5

    movsd %xmm13, %xmm6
    subsd %xmm0, %xmm6
    divsd %xmm8, %xmm6
    maxsd %xmm14, %xmm6
    minsd %xmm10, %xmm6

    movsd -48(%rax), %xmm0
    movsd 64(%rax), %xmm1
    comisd %xmm0, %xmm1
    jb .Luj2_less
    movsd %xmm10, %xmm6
    jmp .Lapply_j2

.Luj2_less:
    movsd %xmm12, %xmm0
    subsd %xmm5, %xmm0
    divsd %xmm9, %xmm0
    maxsd %xmm14, %xmm0
    minsd %xmm10, %xmm0
    maxsd %xmm6, %xmm0
    movsd %xmm0, %xmm6

.Lapply_j2:
    minsd %xmm6, %xmm15

    // ---- j = i+1 ----
    movq %rbx, %r8
    addq $1, %r8
    imulq $56, %r8, %rcx
    addq $168, %rcx
    leaq (%r12,%rcx), %rax

    movsd -112(%rax), %xmm0
    movsd 112(%rax), %xmm1
    subsd %xmm0, %xmm1
    andpd .LC7(%rip), %xmm1

    movsd -56(%rax), %xmm0
    movsd 56(%rax), %xmm2
    subsd %xmm0, %xmm2
    andpd .LC7(%rip), %xmm2

    maxsd %xmm14, %xmm1
    movsd %xmm2, %xmm0
    divsd %xmm1, %xmm0

    movsd 40(%rax), %xmm3
    movsd 32(%rax), %xmm4
    mulsd %xmm4, %xmm3
    movsd %xmm2, %xmm5
    divsd %xmm3, %xmm5

    movsd %xmm13, %xmm6
    subsd %xmm0, %xmm6
    divsd %xmm8, %xmm6
    maxsd %xmm14, %xmm6
    minsd %xmm10, %xmm6

    movsd -48(%rax), %xmm0
    movsd 64(%rax), %xmm1
    comisd %xmm0, %xmm1
    jb .Luj3_less
    movsd %xmm10, %xmm6
    jmp .Lapply_j3

.Luj3_less:
    movsd %xmm12, %xmm0
    subsd %xmm5, %xmm0
    divsd %xmm9, %xmm0
    maxsd %xmm14, %xmm0
    minsd %xmm10, %xmm0
    maxsd %xmm6, %xmm0
    movsd %xmm0, %xmm6

.Lapply_j3:
    minsd %xmm6, %xmm15

    movsd %xmm15, (%r13,%rbx,8)

    incq %rbx
    jmp .Lloop_i

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
.LC0: .double 1e-99
.LC1: .double 0.85
.LC2: .double 0.75
.LC4: .double 1.0
.LC5: .double 0.1
.LC6: .double 0.5
.LC7: .quad 0x7FFFFFFFFFFFFFFF

    .size spark_flattening, .-spark_flattening
