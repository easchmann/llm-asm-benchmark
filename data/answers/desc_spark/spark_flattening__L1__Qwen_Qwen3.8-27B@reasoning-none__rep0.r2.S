/*
 * spark_flattening: x86-64 implementation
 *
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * q: (n+6) cells, 7 doubles per cell.
 *   Cell i (0..n-1) data is at q + 7*(i+3)
 *   Fields: [0]=density, [1]=vx, [2]=vy, [3]=vz, [4]=pressure, [5]=gamma, [6]=e
 *
 * For each cell i, compute m = min over j in {i-1, i, i+1} of f(j)
 * where f(j) is the MinMod-style flattening limiter.
 */

    .text
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rax

    movq    %rdi, %r8       # r8 = n
    movq    %rsi, %rbx      # rbx = q
    movq    %rdx, %r12      # r12 = flat

    # Load constants
    movsd   .Lzero(%rip), %xmm8      # 0.0
    movsd   .Lone(%rip), %xmm10      # 1.0
    movsd   .Leps(%rip), %xmm11      # 1e-99
    movsd   .L085(%rip), %xmm12      # 0.85
    movsd   .L075(%rip), %xmm13      # 0.75
    movsd   .L010(%rip), %xmm14      # 0.10 = 0.85 - 0.75
    movsd   .L050(%rip), %xmm15      # 0.50 = 0.75 - 0.25

    # n < 1: nothing to do
    cmpq    $0, %r8
    jle     .Ldone

    # i = 0
    xorq    %rax, %rax      # rax = i = 0

.Louter:
    # m = 1.0
    movsd   %xmm10, %xmm0

    # For j = i-1, i, i+1
    movq    %rax, %rcx      # rcx = i-1
    subq    $1, %rcx

.Linner:
    # offset for cell rcx: (rcx + 3) * 56
    leaq    (%rcx, $3), %r9
    imulq   $56, %r9
    addq    %rbx, %r9       # r9 = &q[cell rcx] = rbx + (rcx+3)*56

    # Offsets relative to r9:
    # p[j+2] = field 4 of cell (rcx+2): r9 + 2*56 + 32 = r9 + 144
    # p[j+1] = field 4 of cell (rcx+1): r9 + 1*56 + 32 = r9 + 88
    # p[j]   = field 4 of cell (rcx+0): r9 + 0*56 + 32 = r9 + 32
    # p[j-1] = field 4 of cell (rcx-1): r9 + (-1)*56 + 32 = r9 - 24
    # p[j-2] = field 4 of cell (rcx-2): r9 + (-2)*56 + 32 = r9 - 80
    # gamma[j] = field 5 of cell (rcx+0): r9 + 40
    # vx[j+1] = field 1 of cell (rcx+1): r9 + 1*56 + 8 = r9 + 64
    # vx[j-1] = field 1 of cell (rcx-1): r9 + (-1)*56 + 8 = r9 - 48

    # Load pressures
    movsd   144(%r9), %xmm1    # p[j+2]
    movsd   88(%r9),  %xmm2    # p[j+1]
    movsd   32(%r9),  %xmm3    # p[j]
    movsd   -24(%r9), %xmm4    # p[j-1]
    movsd   -80(%r9), %xmm5    # p[j-2]

    # d2 = |p[j+2] - p[j-2]| = |xmm1 - xmm5|
    movsd   %xmm1, %xmm6
    subsd   %xmm5, %xmm6       # xmm6 = p[j+2] - p[j-2]
    movsd   %xmm5, %xmm7
    subsd   %xmm1, %xmm7       # xmm7 = p[j-2] - p[j+2]
    maxsd   %xmm7, %xmm6       # xmm6 = d2

    # d1 = |p[j+1] - p[j-1]| = |xmm2 - xmm4|
    movsd   %xmm2, %xmm1       # reuse xmm1
    subsd   %xmm4, %xmm1       # xmm1 = p[j+1] - p[j-1]
    movsd   %xmm4, %xmm7
    subsd   %xmm2, %xmm7       # xmm7 = p[j-1] - p[j+1]
    maxsd   %xmm7, %xmm1       # xmm1 = d1

    # Save d1 before computing beta
    movsd   %xmm1, %xmm2       # xmm2 = d1 (saved)

    # beta = d1 / max(d2, eps)
    maxsd   %xmm11, %xmm6      # xmm6 = max(d2, eps)
    divsd   %xmm6, %xmm1       # xmm1 = beta

    # gamma_p = gamma[j] * p[j]
    movsd   40(%r9), %xmm6     # gamma[j]
    mulsd   %xmm3, %xmm6       # xmm6 = gamma[j] * p[j]

    # z = d1 / gamma_p
    divsd   %xmm6, %xmm2       # xmm2 = d1 / gamma_p = z

    # f = max(0, min(1, (0.85 - beta) / 0.1))
    movsd   %xmm12, %xmm7      # 0.85
    subsd   %xmm1, %xmm7       # xmm7 = 0.85 - beta
    divsd   %xmm14, %xmm7      # xmm7 = (0.85 - beta) / 0.1
    minsd   %xmm10, %xmm7      # xmm7 = min(1, xmm7)
    maxsd   %xmm8, %xmm7       # xmm7 = max(0, xmm7) = f (initial)

    # Load vx values
    movsd   64(%r9), %xmm6     # vx[j+1]
    movsd   -48(%r9), %xmm5    # vx[j-1]

    # Compare vx[j+1] < vx[j-1]
    # ucomisd %xmm5, %xmm6: compares xmm6 with xmm5
    # If xmm6 < xmm5 (vx[j+1] < vx[j-1]), CF=1
    ucomisd %xmm5, %xmm6
    jb      .Lvx_less

    # else: f = 1
    movsd   %xmm10, %xmm7      # f = 1
    jmp     .Lupdate_m

.Lvx_less:
    # f = max(f, min(1, (0.75 - z) / 0.5))
    # Compute f_alt = min(1, (0.75 - z) / 0.5)
    movsd   %xmm13, %xmm1      # 0.75
    subsd   %xmm2, %xmm1       # xmm1 = 0.75 - z
    divsd   %xmm15, %xmm1      # xmm1 = (0.75 - z) / 0.5
    minsd   %xmm10, %xmm1      # xmm1 = min(1, xmm1) = f_alt
    maxsd   %xmm1, %xmm7       # f = max(f, f_alt)

.Lupdate_m:
    # m = min(m, f) = min(xmm0, xmm7)
    minsd   %xmm7, %xmm0

    # Next j
    addq    $1, %rcx
    cmpq    %rax, %rcx
    jle     .Linner

    # Store m to flat[i]
    # flat[i] is at r12 + i*8
    movsd   %xmm0, (%r12, %rax, 8)

    # Next i
    addq    $1, %rax
    cmpq    %r8, %rax
    jl      .Louter

.Ldone:
    popq    %rax
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.Lzero:
    .quad 0x0000000000000000  # 0.0
.Lone:
    .quad 0x3FF0000000000000  # 1.0
.Leps:
    .quad 0xB333333333333333  # 1e-99 (approximate)
.L085:
    .quad 0x3FEB99999999999A  # 0.85
.L075:
    .quad 0x3FE8000000000000  # 0.75
.L010:
    .quad 0x3FB999999999999A  # 0.10
.L050:
    .quad 0x3FE0000000000000  # 0.50

    .size spark_flattening, .-spark_flattening
