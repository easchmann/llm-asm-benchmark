.text
.globl spark_flattening
.type spark_flattening,@function

# void spark_flattening(long n, const double *q, double *flat)
spark_flattening:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r15          # n
    mov %rsi, %r14          # q base
    mov %rdx, %r13          # flat
    xor %rbx, %rbx          # i = 0

.Lloop_i:
    cmp %r15, %rbx
    jge .Ldone

    lea -1(%rbx), %r12
    call compute_f
    movsd %xmm0, %xmm12

    mov %rbx, %r12
    call compute_f
    movsd %xmm0, %xmm13

    lea 1(%rbx), %r12
    call compute_f
    movsd %xmm0, %xmm14

    minsd %xmm13, %xmm12
    minsd %xmm14, %xmm12
    movsd %xmm12, (%r13, %rbx, 8)

    inc %rbx
    jmp .Lloop_i

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

# compute_f: j in r12 -> result in xmm0
# clobbers xmm0-xmm11, rax
compute_f:
    lea -2(%r12), %rax
    add $3, %rax
    imul $56, %rax, %rax
    add %r14, %rax            # ptr to cell j-2
    movsd 32(%rax), %xmm0      # p(j-2)

    add $56, %rax               # cell j-1
    movsd 32(%rax), %xmm1        # p(j-1)
    movsd 8(%rax), %xmm2          # vx(j-1)

    add $56, %rax                   # cell j
    movsd 32(%rax), %xmm3             # p(j)
    movsd 40(%rax), %xmm4               # gamma(j)

    add $56, %rax                        # cell j+1
    movsd 32(%rax), %xmm5                  # p(j+1)
    movsd 8(%rax), %xmm6                     # vx(j+1)

    add $56, %rax                              # cell j+2
    movsd 32(%rax), %xmm7                         # p(j+2)

    # d = |p(j+1) - p(j-1)|
    subsd %xmm1, %xmm5
    andpd mask_abs(%rip), %xmm5          # xmm5 = d

    # denom = |p(j+2) - p(j-2)|
    subsd %xmm0, %xmm7
    andpd mask_abs(%rip), %xmm7
    movsd c_eps(%rip), %xmm8
    maxsd %xmm8, %xmm7                     # denom

    # beta = d/denom
    movsd %xmm5, %xmm9
    divsd %xmm7, %xmm9                       # beta

    # z = d/(gamma*p(j))
    mulsd %xmm3, %xmm4                        # gamma*p(j)
    movsd %xmm5, %xmm10
    divsd %xmm4, %xmm10                         # z

    comisd %xmm2, %xmm6     # compare vx(j+1) vs vx(j-1)
    jb .Lless

    movsd c_one(%rip), %xmm0
    ret

.Lless:
    movsd c_085(%rip), %xmm0
    subsd %xmm9, %xmm0
    movsd c_010(%rip), %xmm11
    divsd %xmm11, %xmm0
    movsd c_zero(%rip), %xmm11
    maxsd %xmm11, %xmm0
    movsd c_one(%rip), %xmm11
    minsd %xmm11, %xmm0

    movsd c_075(%rip), %xmm1
    subsd %xmm10, %xmm1
    movsd c_050(%rip), %xmm11
    divsd %xmm11, %xmm1
    movsd c_one(%rip), %xmm11
    minsd %xmm11, %xmm1

    maxsd %xmm1, %xmm0
    ret

.size spark_flattening, . - spark_flattening

.section .rodata
.align 16
mask_abs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.align 8
c_085: .double 0.85
c_075: .double 0.75
c_010: .double 0.10
c_050: .double 0.50
c_one: .double 1.0
c_zero: .double 0.0
c_eps: .double 1e-99
