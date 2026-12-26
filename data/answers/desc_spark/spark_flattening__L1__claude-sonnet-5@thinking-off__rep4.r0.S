# void spark_flattening(long n, const double *q, double *flat)
#
# Memory layout: q holds n+6 cells, indices -3..n+2, 7 doubles per cell:
#   field 0 = density, 1 = x-vel, 2 = y-vel, 3 = z-vel,
#   4 = pressure, 5 = gamma, 6 = internal energy per unit volume
# cell i is stored at index (i+3); field v of cell i is q[7*(i+3)+v]
#
# flat[i] = min over j in {i-1, i, i+1} of f(j), where:
#   d1 = |p[j+1] - p[j-1]|
#   d2 = |p[j+2] - p[j-2]|
#   beta = d1 / max(d2, 1e-99)
#   z = d1 / (gamma[j] * p[j])
#   f0 = clamp01((0.85 - beta) / 0.10)
#   if u[j+1] < u[j-1]:
#       f = max(f0, clamp01((0.75 - z) / 0.50))
#   else:
#       f = 1
#
# SysV AMD64 calling convention: rdi = n, rsi = q, rdx = flat
#
# Register plan for the per-j computation (function .Lcompute_f):
#   rcx = pointer to "cell j" slot, i.e. q + 7*(j+3)*8 = q + 56*(j+3)
#   We instead pass in r8 = pointer to q[7*(j+3)] (the start of cell j's record)
#   Returns f in xmm0.
#
# Outer loop:
#   rax = i (0..n-1)
#   r9  = pointer to q[7*(i+3)] (start of cell i's record), advanced by 56 bytes each iter
#   rdx = flat pointer, advanced by 8 bytes each iter
#   r10 = n (saved copy of rdi)

.globl spark_flattening
.text

spark_flattening:
    test    rdi, rdi
    jle     .Ldone

    mov     r10, rdi            # r10 = n
    mov     r9, rsi             # r9 = q
    add     r9, 24              # r9 = &q[7*3] = pointer to cell 0's record (since i=0 -> index i+3=3, offset 7*3*8=168... )
    # wait: offset must be 7*(i+3)*8 bytes = 56*(i+3) bytes.
    # for i=0: 56*3 = 168 bytes. Let's redo this properly below using a label-free restart.
    jmp     .Lsetup

.Lsetup:
    mov     r9, rsi
    add     r9, 168             # r9 = q + 168 = &q[7*3], start of cell 0 record
    mov     r11, rdx            # r11 = flat pointer (output), rdx will be reused as scratch
    xor     rax, rax            # i = 0

.Louter:
    # compute f for j = i-1 (record pointer = r9 - 56)
    lea     r8, [r9-56]
    call    .Lcompute_f
    vmovsd  %xmm0, %xmm1        # m = f(i-1)

    # compute f for j = i (record pointer = r9)
    mov     r8, r9
    call    .Lcompute_f
    vminsd  %xmm0, %xmm1, %xmm1

    # compute f for j = i+1 (record pointer = r9 + 56)
    lea     r8, [r9+56]
    call    .Lcompute_f
    vminsd  %xmm0, %xmm1, %xmm1

    vmovsd  %xmm1, (%r11)

    add     r9, 56
    add     r11, 8
    inc     rax
    cmp     rax, r10
    jl      .Louter

.Ldone:
    ret

# ------------------------------------------------------------------
# .Lcompute_f: compute f for cell whose record starts at r8
#   (i.e. r8 points to q[7*(j+3)], the density field of cell j)
# Uses fields relative to r8:
#   p[j]   = r8 + 32   (field 4)
#   gamma[j] = r8 + 40 (field 5)
#   p[j-1] = r8 - 56 + 32 = r8 - 24
#   p[j+1] = r8 + 56 + 32 = r8 + 88
#   p[j-2] = r8 - 112 + 32 = r8 - 80
#   p[j+2] = r8 + 112 + 32 = r8 + 144
#   u[j-1] = r8 - 56 + 8  = r8 - 48
#   u[j+1] = r8 + 56 + 8  = r8 + 64
#
# Returns result in xmm0. Clobbers xmm0-xmm7. Preserves r8, r9, r10, r11, rax, rdx(unused), rcx(unused).
# This is a leaf "function" called via `call`; it must preserve all registers
# used by the caller across the call except xmm0.. and it does, since it only
# touches xmm registers and does not touch any GPRs.
# ------------------------------------------------------------------
.Lcompute_f:
    vmovsd  88(%r8), %xmm0       # p[j+1]
    vmovsd  -24(%r8), %xmm2      # p[j-1]
    vsubsd  %xmm2, %xmm0, %xmm3
    vandpd  .Lfabs_mask(%rip), %xmm3, %xmm3   # d1 = |p[j+1]-p[j-1]|

    vmovsd  144(%r8), %xmm4      # p[j+2]
    vmovsd  -80(%r8), %xmm5      # p[j-2]
    vsubsd  %xmm5, %xmm4, %xmm6
    vandpd  .Lfabs_mask(%rip), %xmm6, %xmm6   # d2 = |p[j+2]-p[j-2]|

    vmovsd  .Ltiny2(%rip), %xmm7
    vmaxsd  %xmm7, %xmm6, %xmm6  # max(d2, 1e-99)
    vdivsd  %xmm6, %xmm3, %xmm1  # beta = d1 / max(d2,1e-99)

    vmovsd  32(%r8), %xmm4       # p[j]
    vmovsd  40(%r8), %xmm5       # gamma[j]
    vmulsd  %xmm4, %xmm5, %xmm5  # gamma[j]*p[j]
    vdivsd  %xmm5, %xmm3, %xmm2  # z = d1 / (gamma[j]*p[j])

    # f0 = clamp01((0.85 - beta)/0.10)
    vmovsd  .Lk85_2(%rip), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4   # 0.85 - beta
    vmovsd  .Linv_denom1_2(%rip), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4   # (0.85-beta)*10
    vmovsd  .Lzero2(%rip), %xmm5
    vmaxsd  %xmm5, %xmm4, %xmm4
    vmovsd  .Lone2(%rip), %xmm5
    vminsd  %xmm5, %xmm4, %xmm4   # f0

    # check u[j+1] < u[j-1]
    vmovsd  64(%r8), %xmm6        # u[j+1]
    vmovsd  -48(%r8), %xmm7       # u[j-1]
    vcomisd %xmm7, %xmm6
    jb      .Lused_z

    # else branch: f = 1.0
    vmovsd  .Lone2(%rip), %xmm0
    ret

.Lused_z:
    # f1 = clamp01((0.75 - z)/0.50)
    vmovsd  .Lk75_2(%rip), %xmm5
    vsubsd  %xmm2, %xmm5, %xmm5    # 0.75 - z
    vmovsd  .Linv_denom2_2(%rip), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5    # *2
    vmovsd  .Lzero2(%rip), %xmm6
    vmaxsd  %xmm6, %xmm5, %xmm5
    vmovsd  .Lone2(%rip), %xmm6
    vminsd  %xmm6, %xmm5, %xmm5    # f1

    vmaxsd  %xmm5, %xmm4, %xmm0    # f = max(f0, f1)
    ret

.section .rodata
.align 16
.Lfabs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.align 8
.Ltiny2:            .double 1e-99
.Lzero2:            .double 0.0
.Lone2:             .double 1.0
.Lk85_2:            .double 0.85
.Lk75_2:            .double 0.75
.Linv_denom1_2:     .double 10.0
.Linv_denom2_2:     .double 2.0
