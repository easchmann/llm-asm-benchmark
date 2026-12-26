.intel_syntax noprefix
.text
.globl spark_flattening
.type spark_flattening,@function

# void spark_flattening(long n, const double *q, double *flat)
# rdi = n, rsi = q, rdx = flat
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

    movsd xmm15, qword ptr [rip + .Lc_1]   # m = 1.0

    lea rbp, [r15 - 1]     # j = i-1
    xor ebx, ebx           # counter 0..2

.Linner:
    # byte offsets for cells j-2, j-1, j, j+1, j+2  (each cell = 56 bytes)
    lea rax, [rbp + 3]
    imul rax, rax, 56       # offset for cell j
    lea rcx, [rbp + 1]
    imul rcx, rcx, 56       # offset for cell j-2
    lea rdx, [rbp + 2]
    imul rdx, rdx, 56       # offset for cell j-1
    lea r9, [rbp + 4]
    imul r9, r9, 56         # offset for cell j+1
    lea r10, [rbp + 5]
    imul r10, r10, 56       # offset for cell j+2

    movsd xmm0, qword ptr [r13 + r9 + 32]    # p[j+1]
    movsd xmm1, qword ptr [r13 + rdx + 32]   # p[j-1]
    subsd xmm0, xmm1
    andpd xmm0, xmm0        # placeholder removed below
    # compute abs via AND with mask
    movsd xmm2, qword ptr [rip + .Lc_absmask]
    andpd xmm0, xmm2                        # d1 = |p[j+1]-p[j-1]|  -> xmm0

    movsd xmm3, qword ptr [r13 + r10 + 32]   # p[j+2]
    movsd xmm4, qword ptr [r13 + rcx + 32]   # p[j-2]
    subsd xmm3, xmm4
    andpd xmm3, xmm2                         # d2 = |p[j+2]-p[j-2]| -> xmm3

    movsd xmm5, qword ptr [rip + .Lc_1e99]
    maxsd xmm3, xmm5                         # max(d2, 1e-99)

    movsd xmm6, xmm0
    divsd xmm6, xmm3                         # beta = d1 / max(d2,1e-99)

    movsd xmm7, qword ptr [r13 + rax + 40]   # gamma[j]
    movsd xmm1, qword ptr [r13 + rax + 32]   # p[j]
    mulsd xmm7, xmm1                         # gamma[j]*p[j]
    movsd xmm3, xmm0
    divsd xmm3, xmm7                         # z = d1 / (gamma[j]*p[j])

    # f = max(0, min(1, (0.85 - beta)/0.10))
    movsd xmm4, qword ptr [rip + .Lc_085]
    subsd xmm4, xmm6                          # 0.85 - beta
    movsd xmm5, qword ptr [rip + .Lc_01]
    divsd xmm4, xmm5                          # (0.85-beta)/0.10
    movsd xmm5, qword ptr [rip + .Lc_1]
    minsd xmm4, xmm5
    movsd xmm5, qword ptr [rip + .Lc_0]
    maxsd xmm4, xmm5                          # f -> xmm4

    movsd xmm1, qword ptr [r13 + r9 + 8]      # u[j+1]
    movsd xmm2, qword ptr [r13 + rdx + 8]     # u[j-1]
    comisd xmm1, xmm2
    jae .Lelse_full

    # f2 = min(1, (0.75 - z)/0.50); f = max(f, f2)
    movsd xmm6, qword ptr [rip + .Lc_075]
    subsd xmm6, xmm3
    movsd xmm7, qword ptr [rip + .Lc_05]
    divsd xmm6, xmm7
    movsd xmm7, qword ptr [rip + .Lc_1]
    minsd xmm6, xmm7
    maxsd xmm4, xmm6
    jmp .Lfdone

.Lelse_full:
    movsd xmm4, qword ptr [rip + .Lc_1]       # f = 1

.Lfdone:
    minsd xmm15, xmm4           # m = min(m, f)

    inc rbp
    inc ebx
    cmp ebx, 3
    jl .Linner

    movsd qword ptr [r14 + r15*8], xmm15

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
.align 8
.Lc_1:
    .quad 0x3ff0000000000000   # 1.0
.Lc_0:
    .quad 0x0000000000000000   # 0.0
.Lc_085:
    .quad 0x3feb333333333333   # 0.85
.Lc_075:
    .quad 0x3fe8000000000000   # 0.75
.Lc_01:
    .quad 0x3fb999999999999a   # 0.10
.Lc_05:
    .quad 0x3fe0000000000000   # 0.50
.Lc_1e99:
    .quad 0x1E3CE628E0DB3E6A   # approx 1e-99 (double bit pattern)
.Lc_absmask:
    .quad 0x7fffffffffffffff
