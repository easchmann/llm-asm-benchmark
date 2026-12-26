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
    leaq (%r12,%rcx), %rax
    // rax = q + 56*(i-1)

    // pressure at j-2 and j+2: p[-?]
    // offsets: p field = 4, so p[j-2] = q[7*(j-2+3)+4] = q[7j+?] 
    // Let's use base = q + 56*j + 4*8
    // j = i-1
    movsd 4*8-112(%rax), %xmm0   // p[j-2]
    movsd 4*8+112(%rax), %xmm1   // p[j+2]
    subsd %xmm0, %xmm1
    andpd .LC7(%rip), %xmm1      // |p[j+2]-p[j-2]| = d2

    movsd 4*8-56(%rax), %xmm0    // p[j-1]
    movsd 4*8+56(%rax), %xmm2    // p[j+1]
    subsd %xmm0, %xmm2
    andpd .LC7(%rip), %xmm2      // |p[j+1]-p[j-1]| = d1

    maxsd %xmm14, %xmm1          // max(d2, 1e-99)
    movsd %xmm2, %xmm0
    divsd %xmm1, %xmm0           // beta = d1/max(d2,1e-99)

    movsd 4*8(%rax), %xmm3       // p[j]
    movsd 6*8(%rax), %xmm4       // gamma[j]
    mulsd %xmm3, %xmm4           // gamma[j]*p[j]
    movsd %xmm2, %xmm5
    divsd %xmm4, %xmm5           // z = d1/(gamma[j]*p[j])

    // f = max(0, min(1, (0.85 - beta)/(0.85-0.75)))
    movsd %xmm13, %xmm6
    subsd %xmm0, %xmm6           // 0.85 - beta
    divsd %xmm8, %xmm6           // /0.1
    maxsd %xmm14, %xmm6          // clamp to >=0 (use 0? Actually max with 0)
    // note: 1e-99 is not 0, but small positive; correct is max(0, ...) 
    // Use xmm7 as zero for max. We'll store 0.0 elsewhere.
    movsd .LC8(%rip), %xmm7      // 0.0
    maxsd %xmm7, %xmm6           // max(0, ...)
    minsd %xmm10, %xmm6          // min(1, ...)

    // check u[j+1] < u[j-1]
    movsd 1*8-48(%rax), %xmm0    // u[j-1]
    movsd 1*8+64(%rax), %xmm1    // u[j+1]
    comisd %xmm0, %xmm1
    jb .Luj1_less
    movsd %xmm10, %xmm6          // f = 1
    jmp .Lapply_j1

.Luj1_less:
    // f = max(f, min(1, (0.75 - z)/(0.75-0.25)))
    movsd %xmm12, %xmm0
    subsd %xmm5, %xmm0           // 0.75 - z
    divsd %xmm9, %xmm0           // /0.5
    maxsd %xmm7, %xmm0           // max(0, ...)
    minsd %xmm10, %xmm0          // min(1, ...)
    maxsd %xmm6, %xmm0
    movsd %xmm0, %xmm6

.Lapply_j1:
    minsd %xmm6, %xmm15          // m = min(m, f)

    // ---- j = i ----
    movq %rbx, %r8
    imulq $56, %r8, %rcx
    leaq (%r12,%rcx), %rax
    // rax = q + 56*i

    movsd 4*8-112(%rax), %xmm0   // p[i-2]
    movsd 4*8+112(%rax), %xmm1   // p[i+2]
    subsd %xmm0, %xmm1
    andpd .LC7(%rip), %xmm1

    movsd 4*8-56(%rax), %xmm0    // p[i-1]
    movsd 4*8+56(%rax), %xmm2    // p[i+1]
    subsd %xmm0, %xmm2
    andpd .LC7(%rip), %xmm2

    maxsd %xmm14, %xmm1
    movsd %xmm2, %xmm0
    divsd %xmm1, %xmm0

    movsd 4*8(%rax), %xmm3       // p[i]
    movsd 6*8(%rax), %xmm4       // gamma[i]
    mulsd %xmm3, %xmm4
    movsd %xmm2, %xmm5
    divsd %xmm4, %xmm5

    movsd %xmm13, %xmm6
    subsd %xmm0, %xmm6
    divsd %xmm8, %xmm6
    maxsd %xmm7, %xmm6
    minsd %xmm10, %xmm6

    movsd 1*8-48(%rax), %xmm0    // u[i-1]
    movsd 1*8+64(%rax), %xmm1    // u[i+1]
    comisd %xmm0, %xmm1
    jb .Luj2_less
    movsd %xmm10, %xmm6
    jmp .Lapply_j2

.Luj2_less:
    movsd %xmm12, %xmm0
    subsd %xmm5, %xmm0
    divsd %xmm9, %xmm0
    maxsd %xmm7, %xmm0
    minsd %xmm10, %xmm0
    maxsd %xmm6, %xmm0
    movsd %xmm0, %xmm6

.Lapply_j2:
    minsd %xmm6, %xmm15

    // ---- j = i+1 ----
    movq %rbx, %r8
    addq $1, %r8
    imulq $56, %r8, %rcx
    leaq (%r12,%rcx), %rax
    // rax = q + 56*(i+1)

    movsd 4*8-112(%rax), %xmm0   // p[(i+1)-2] = p[i-1]
    movsd 4*8+112(%rax), %xmm1   // p[(i+1)+2] = p[i+3]
    subsd %xmm0, %xmm1
    andpd .LC7(%rip), %xmm1

    movsd 4*8-56(%rax), %xmm0    // p[(i+1)-1] = p[i]
    movsd 4*8+56(%rax), %xmm2    // p[(i+1)+1] = p[i+2]
    subsd %xmm0, %xmm2
    andpd .LC7(%rip), %xmm2

    maxsd %xmm14, %xmm1
    movsd %xmm2, %xmm0
    divsd %xmm1, %xmm0

    movsd 4*8(%rax), %xmm3       // p[i+1]
    movsd 6*8(%rax), %xmm4       // gamma[i+1]
    mulsd %xmm3, %xmm4
    movsd %xmm2, %xmm5
    divsd %xmm4, %xmm5

    movsd %xmm13, %xmm6
    subsd %xmm0, %xmm6
    divsd %xmm8, %xmm6
    maxsd %xmm7, %xmm6
    minsd %xmm10, %xmm6

    movsd 1*8-48(%rax), %xmm0    // u[i]
    movsd 1*8+64(%rax), %xmm1    // u[i+2]
    comisd %xmm0, %xmm1
    jb .Luj3_less
    movsd %xmm10, %xmm6
    jmp .Lapply_j3

.Luj3_less:
    movsd %xmm12, %xmm0
    subsd %xmm5, %xmm0
    divsd %xmm9, %xmm0
    maxsd %xmm7, %xmm0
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
.LC8: .double 0.0
