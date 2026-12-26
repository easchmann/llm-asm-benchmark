.intel_syntax noprefix
.text
.globl spark_flattening
.type spark_flattening,@function

# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
#
# Q(i,v) = q[7*(i+3)+v]  -> base offset for cell i is (i+3)*56 bytes from q
# We compute f(ii) for ii in [i-1, i+1], flat[i] = min of the three f's.
# To avoid redundant recomputation complexity, just compute f(ii) directly
# for each ii as needed (helper done inline via a local function-like block).

spark_flattening:
    push rbx
    push r12
    push r13
    push r14
    push r15
    push rbp

    # rdi = n, rsi = q, rdx = flat
    mov r12, rdi          # n
    mov r13, rsi          # q
    mov r14, rdx          # flat

    xor r15, r15          # i = 0

.Louter:
    cmp r15, r12
    jge .Ldone

    movsd xmm0, qword ptr [rip + .Lone]   # m = 1.0
    movaps xmm8, xmm0

    lea rbx, [r15 - 1]     # ii = i-1
    mov rbp, 3             # loop counter: 3 iterations ii = i-1, i, i+1

.Linner:
    # compute f(ii) into xmm1
    # cell index helper: Qcell(idx) = q + (idx+3)*56
    # Q(ii+1,PRES), Q(ii-1,PRES), Q(ii+2,PRES), Q(ii-2,PRES)
    # Q(ii,GAMC), Q(ii,PRES), Q(ii+1,VELX), Q(ii-1,VELX)

    lea rax, [rbx + 1]
    add rax, 3
    imul rax, rax, 56
    add rax, r13
    movsd xmm2, qword ptr [rax + 32]   # PRES(ii+1)

    lea rax, [rbx - 1]
    add rax, 3
    imul rax, rax, 56
    add rax, r13
    movsd xmm3, qword ptr [rax + 32]   # PRES(ii-1)

    movsd xmm4, xmm2
    subsd xmm4, xmm3                   # dp

    lea rax, [rbx + 2]
    add rax, 3
    imul rax, rax, 56
    add rax, r13
    movsd xmm5, qword ptr [rax + 32]   # PRES(ii+2)

    lea rax, [rbx - 2]
    add rax, 3
    imul rax, rax, 56
    add rax, r13
    movsd xmm6, qword ptr [rax + 32]   # PRES(ii-2)

    movsd xmm7, xmm5
    subsd xmm7, xmm6                   # dp2

    # ad = fabs(dp)
    movsd xmm9, xmm4
    andpd xmm9, qword ptr [rip + .Labsmask]  # ad

    # ad2 = fabs(dp2)
    movsd xmm10, xmm7
    andpd xmm10, qword ptr [rip + .Labsmask] # ad2

    # ad2clamp = max(ad2, 1e-99)
    movsd xmm11, xmm10
    maxsd xmm11, qword ptr [rip + .Ltiny]

    # beta = ad / ad2clamp
    movsd xmm12, xmm9
    divsd xmm12, xmm11                  # beta

    # Q(ii,GAMC), Q(ii,PRES)
    lea rax, [rbx + 3]
    imul rax, rax, 56
    add rax, r13
    movsd xmm13, qword ptr [rax + 40]  # GAMC(ii)
    movsd xmm14, qword ptr [rax + 32]  # PRES(ii)

    mulsd xmm13, xmm14                  # gamc*pres
    movsd xmm15, xmm9
    divsd xmm15, xmm13                  # z

    # f = (0.85 - beta)/(0.85-0.75)
    movsd xmm1, qword ptr [rip + .Lc085]
    subsd xmm1, xmm12
    mulsd xmm1, qword ptr [rip + .Linv010]
    minsd xmm1, qword ptr [rip + .Lone]
    maxsd xmm1, qword ptr [rip + .Lzero]

    # VELX(ii+1), VELX(ii-1)
    lea rax, [rbx + 1]
    add rax, 3
    imul rax, rax, 56
    add rax, r13
    movsd xmm2, qword ptr [rax + 8]    # VELX(ii+1)

    lea rax, [rbx - 1]
    add rax, 3
    imul rax, rax, 56
    add rax, r13
    movsd xmm3, qword ptr [rax + 8]    # VELX(ii-1)

    comisd xmm2, xmm3
    jae .Lelse_f1

    # fz = (0.75 - z)/(0.75-0.25)
    movsd xmm4, qword ptr [rip + .Lc075]
    subsd xmm4, xmm15
    mulsd xmm4, qword ptr [rip + .Linv050]
    minsd xmm4, qword ptr [rip + .Lone]
    maxsd xmm4, qword ptr [rip + .Lzero]

    maxsd xmm1, xmm4
    jmp .Lfdone

.Lelse_f1:
    movsd xmm1, qword ptr [rip + .Lone]

.Lfdone:
    minsd xmm0, xmm1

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
