.intel_syntax noprefix
.text
.globl spark_flattening
.type spark_flattening,@function

# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
#
# Q(i,v) = q[7*(i+3)+v]  -> base offset for cell i is (i+3)*56 bytes from q

spark_flattening:
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp

    mov r12, rdi          # n
    mov r13, rsi          # q
    mov r14, rdx          # flat

    xor r15, r15          # i = 0

.Louter:
    cmp r15, r12
    jge .Ldone

    movsd xmm0, qword ptr [rip + .Lone]   # m = 1.0

    lea rbx, [r15 - 1]     # ii = i-1
    mov rbp, 3             # loop counter: 3 iterations ii = i-1, i, i+1

.Linner:
    # Q(ii+1,PRES)
    lea rax, [rbx + 1]
    add rax, 3
    imul rax, rax, 56
    add rax, r13
    movsd xmm2, qword ptr [rax + 32]

    # Q(ii-1,PRES)
    lea rax, [rbx - 1]
    add rax, 3
    imul rax, rax, 56
    add rax, r13
    movsd xmm3, qword ptr [rax + 32]

    movsd xmm4, xmm2
    subsd xmm4, xmm3                   # dp

    # Q(ii+2,PRES)
    lea rax, [rbx + 2]
    add rax, 3
    imul rax, rax, 56
    add rax, r13
    movsd xmm5, qword ptr [rax + 32]

    # Q(ii-2,PRES)
    lea rax, [rbx - 2]
    add rax, 3
    imul rax, rax, 56
    add rax, r13
    movsd xmm6, qword ptr [rax + 32]

    movsd xmm7, xmm5
    subsd xmm7, xmm6                   # dp2

    # ad = fabs(dp)
    movq xmm9, xmm4
    movsd xmm10, qword ptr [rip + .Labsmask]
    andpd xmm9, xmm10                  # ad

    # ad2 = fabs(dp2)
    movq xmm11, xmm7
    andpd xmm11, xmm10                 # ad2

    # ad2clamp = max(ad2, 1e-99)
    movsd xmm12, xmm11
    maxsd xmm12, qword ptr [rip + .Ltiny]

    # beta = ad / ad2clamp
    movsd xmm13, xmm9
    divsd xmm13, xmm12                  # beta

    # Q(ii,GAMC), Q(ii,PRES)
    lea rax, [rbx + 3]
    imul rax, rax, 56
    add rax, r13
    movsd xmm14, qword ptr [rax + 40]  # GAMC(ii)
    movsd xmm15, qword ptr [rax + 32]  # PRES(ii)

    mulsd xmm14, xmm15                  # gamc*pres
    movsd xmm1, xmm9
    divsd xmm1, xmm14                   # z

    # f = (0.85 - beta)/(0.85-0.75)
    movsd xmm2, qword ptr [rip + .Lc085]
    subsd xmm2, xmm13
    mulsd xmm2, qword ptr [rip + .Linv010]
    minsd xmm2, qword ptr [rip + .Lone]
    maxsd xmm2, qword ptr [rip + .Lzero]   # f in xmm2

    # VELX(ii+1), VELX(ii-1)
    lea rax, [rbx + 1]
    add rax, 3
    imul rax, rax, 56
    add rax, r13
    movsd xmm3, qword ptr [rax + 8]    # VELX(ii+1)

    lea rax, [rbx - 1]
    add rax, 3
    imul rax, rax, 56
    add rax, r13
    movsd xmm4, qword ptr [rax + 8]    # VELX(ii-1)

    comisd xmm3, xmm4
    jae .Lelse_f1

    # fz = (0.75 - z)/(0.75-0.25)
    movsd xmm5, qword ptr [rip + .Lc075]
    subsd xmm5, xmm1
    mulsd xmm5, qword ptr [rip + .Linv050]
    minsd xmm5, qword ptr [rip + .Lone]
    maxsd xmm5, qword ptr [rip + .Lzero]

    maxsd xmm2, xmm5
    jmp .Lfdone

.Lelse_f1:
    movsd xmm2, qword ptr [rip + .Lone]

.Lfdone:
    minsd xmm0, xmm2

    inc rbx
    dec rbp
    jnz .Linner

    movsd qword ptr [r14 + r15*8], xmm0

    inc r15
    jmp .Louter

.Ldone:
    pop rbp
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.section .rodata
.align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.align 8
.Lone:
    .double 1.0
.Lzero:
    .double 0.0
.Ltiny:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Linv010:
    .double 10.0
.Linv050:
    .double 2.0
