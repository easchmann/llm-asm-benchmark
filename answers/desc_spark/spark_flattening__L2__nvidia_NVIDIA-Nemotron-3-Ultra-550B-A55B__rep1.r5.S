.section .rodata
.align 16
const_eta:        .double 1e-99
const_0_85:       .double 0.85
const_0_75:       .double 0.75
const_0_1:        .double 0.1
const_0_5:        .double 0.5
const_1:          .double 1.0
const_0:          .double 0.0
const_abs_mask:   .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

.section .text
.globl spark_flattening
.type spark_flattening, @function

.macro COMPUTE_F base out
    # base: register holding address of cell j (start of 7 doubles)
    # out: destination xmm register for f_j
    
    # Delta_p = |p_{j+1} - p_{j-1}|
    vmovsd 88(\base), %xmm4       # p_{j+1} at offset 56+32=88
    vmovsd -24(\base), %xmm5      # p_{j-1} at offset -56+32=-24
    vsubsd %xmm5, %xmm4, %xmm4    # p_{j+1} - p_{j-1}
    vandpd %xmm15, %xmm4, %xmm4   # |Delta_p|

    # denom_b = max(eta, |p_{j+2} - p_{j-2}|)
    vmovsd 144(\base), %xmm5      # p_{j+2} at offset 112+32=144
    vmovsd -80(\base), %xmm6      # p_{j-2} at offset -112+32=-80
    vsubsd %xmm6, %xmm5, %xmm5    # p_{j+2} - p_{j-2}
    vandpd %xmm15, %xmm5, %xmm5   # |p_{j+2} - p_{j-2}|
    vmaxsd %xmm8, %xmm5, %xmm5    # max(eta, ...)

    # b = Delta_p / denom_b
    vdivsd %xmm5, %xmm4, %xmm7    # b in xmm7

    # Z = Delta_p / (gamma_j * p_j)
    vmovsd 40(\base), %xmm5       # gamma_j at offset 40
    vmovsd 32(\base), %xmm6       # p_j at offset 32
    vmulsd %xmm6, %xmm5, %xmm5    # gamma_j * p_j
    vdivsd %xmm5, %xmm4, %xmm6    # Z in xmm6

    # a = max(0, min(1, (0.85 - b) / 0.1))
    vsubsd %xmm7, %xmm9, %xmm5    # 0.85 - b
    vdivsd %xmm11, %xmm5, %xmm5   # / 0.1
    vmaxsd %xmm14, %xmm5, %xmm5   # max(0, ...)
    vminsd %xmm13, %xmm5, %xmm5   # min(1, ...) -> a in xmm5

    # f = 1 if u_{j+1} >= u_{j-1} else max(a, min(1, (0.75 - Z)/0.5))
    vmovsd 64(\base), %xmm7       # u_{j+1} at offset 56+8=64
    vmovsd -48(\base), %xmm4      # u_{j-1} at offset -56+8=-48
    vucomisd %xmm4, %xmm7         # compare u_{j+1} (xmm7) with u_{j-1} (xmm4)
    jb .L_u_less_\@               # jump if u_{j+1} < u_{j-1} (CF=1)
    vmovapd %xmm13, \out          # f = 1.0
    jmp .L_done_\@
.L_u_less_\@:
    vsubsd %xmm6, %xmm10, %xmm7   # 0.75 - Z
    vdivsd %xmm12, %xmm7, %xmm7   # / 0.5
    vmaxsd %xmm14, %xmm7, %xmm7   # max(0, ...)
    vminsd %xmm13, %xmm7, %xmm7   # min(1, ...) -> f_part in xmm7
    vmaxsd %xmm7, %xmm5, \out     # f = max(a, f_part)
.L_done_\@:
.endm

spark_flattening:
    # rdi = n, rsi = q, rdx = flat
    movq %rdi, %r10                # save n in r10

    # Load constants into xmm8-xmm15
    vmovsd const_eta(%rip), %xmm8
    vmovsd const_0_85(%rip), %xmm9
    vmovsd const_0_75(%rip), %xmm10
    vmovsd const_0_1(%rip), %xmm11
    vmovsd const_0_5(%rip), %xmm12
    vmovsd const_1(%rip), %xmm13
    vmovsd const_0(%rip), %xmm14
    vmovdqu const_abs_mask(%rip), %xmm15   # unaligned load for mask

    # Initialize cell_ptr to cell -1: q + 56*(-1+3) = q + 112
    leaq 112(%rsi), %r9            # %r9 = cell_ptr

    # Compute f_{-1}, f_0, f_1
    COMPUTE_F %r9, %xmm2           # f_{-1} -> xmm2
    addq $56, %r9                  # advance to cell 0
    COMPUTE_F %r9, %xmm1           # f_0 -> xmm1
    addq $56, %r9                  # advance to cell 1
    COMPUTE_F %r9, %xmm0           # f_1 -> xmm0

    # flat[0] = min(f_{-1}, f_0, f_1)
    vminsd %xmm1, %xmm2, %xmm3     # min(f_0, f_{-1})
    vminsd %xmm0, %xmm3, %xmm3     # min(f_1, ...)
    vmovsd %xmm3, (%rdx)           # store flat[0]

    # If n == 1, return
    cmpq $1, %r10
    je .L_return

    # Setup for loop: j from 2 to n
    leaq 8(%rdx), %r8              # %r8 = flat_ptr (points to flat[1])
    movq $2, %rcx                  # %rcx = j = 2

.L_loop:
    addq $56, %r9                  # advance cell_ptr to cell j
    COMPUTE_F %r9, %xmm3           # compute f_j -> xmm3

    # flat[j-1] = min(f_{j-2}, f_{j-1}, f_j) = min(xmm1, xmm0, xmm3)
    vminsd %xmm0, %xmm1, %xmm4     # min(f_{j-1}, f_{j-2})
    vminsd %xmm3, %xmm4, %xmm4     # min(f_j, ...)
    vmovsd %xmm4, (%r8)            # store flat[j-1]

    # Shift registers: f_{j-2}=xmm1, f_{j-1}=xmm0, f_j=xmm3
    vmovapd %xmm1, %xmm2
    vmovapd %xmm0, %xmm1
    vmovapd %xmm3, %xmm0

    addq $8, %r8                   # advance flat_ptr
    incq %rcx                      # j++
    cmpq %r10, %rcx                # compare j with n
    jle .L_loop                    # loop while j <= n

.L_return:
    ret

.size spark_flattening, .-spark_flattening
