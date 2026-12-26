# ni_flattening: x86-64 SSE2 implementation
# System V AMD64 ABI:
#   %rdi = n (long)
#   %rsi = q (const double*)
#   %rdx = flat (double*)
#
# Each cell i (0..n-1) reads from q:
#   The cell index in the array is j = i+2 (since cells are numbered -2 to n+1)
#   q stores 7 doubles per cell: density, x-vel, y-vel, z-vel, pressure, gamma, internal energy
#   value v of cell j is at q[7*j + v]
#
# For cell i:
#   j = i + 2
#   p_i     = q[7*(i+2) + 4]
#   u_i     = q[7*(i+2) + 1]
#   gamma_i = q[7*(i+2) + 5]
#
#   p_{i-1} = q[7*(i+1) + 4]
#   p_{i+1} = q[7*(i+3) + 4]
#   u_{i+1} = q[7*(i+3) + 1]
#
#   p_{i-2} = q[7*i + 4]
#   p_{i+2} = q[7*(i+4) + 4]
#
# Offsets from base &q[7*i]:
#   p_{i-2}: offset 4*8 = 32  -> wait, let me recalculate
#
# Let me recompute carefully.
# q[7*(i+2)+4] = q[7i + 14 + 4] = q[7i + 18] -> byte offset 18*8 = 144
# q[7*(i+1)+4] = q[7i + 7 + 4]  = q[7i + 11] -> byte offset 11*8 = 88
# q[7*(i+3)+4] = q[7i + 21 + 4] = q[7i + 25] -> byte offset 25*8 = 200
# q[7*i+4]     = q[7i + 4]      = q[7i + 4]  -> byte offset 4*8 = 32
# q[7*(i+4)+4] = q[7i + 28 + 4] = q[7i + 32] -> byte offset 32*8 = 256
# q[7*(i+2)+1] = q[7i + 14 + 1] = q[7i + 15] -> byte offset 15*8 = 120
# q[7*(i+3)+1] = q[7i + 21 + 1] = q[7i + 22] -> byte offset 22*8 = 176
# q[7*(i+2)+5] = q[7i + 14 + 5] = q[7i + 19] -> byte offset 19*8 = 152

    .section .rodata
.Leta:
    .quad 0x3F0921FB54442D18    # 1e-99
.Lzero:
    .quad 0x0000000000000000    # 0.0
.Lone:
    .quad 0x3FF0000000000000    # 1.0
.Lc85:
    .quad 0x3FEC147AE147AE14    # 0.85
.Lc75:
    .quad 0x3FE921FB54442D18    # 0.75
.Lc10:
    .quad 0x3FBA3D70A3D70A3D    # 0.10
.Lc50:
    .quad 0x3FE0000000000000    # 0.50

    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    movq    %rdi, %rbx      # rbx = n
    movq    %rsi, %r14      # r14 = q base
    movq    %rdx, %r15      # r15 = flat base

    # Load constants into XMM registers
    movsd   $.Leta, %xmm0       # xmm0 = eta = 1e-99
    movsd   $.Lone, %xmm1       # xmm1 = 1.0
    movsd   $.Lc85, %xmm2       # xmm2 = 0.85
    movsd   $.Lc75, %xmm3       # xmm3 = 0.75
    movsd   $.Lc10, %xmm4       # xmm4 = 0.10
    movsd   $.Lc50, %xmm5       # xmm5 = 0.50

    testq   %rbx, %rbx
    jle     .Ldone

    xorl    %ecx, %ecx          # ecx = i = 0

.Lloop:
    # r12 = &q[7*i] (byte offset 7*8*i = 56*i from q)
    leaq    (,%rcx,56), %r12
    addq    %r14, %r12

    # Load values
    movsd   32(%r12),  %xmm6    # p_{i-2} = q[7i+4]
    movsd   88(%r12),  %xmm7    # p_{i-1} = q[7i+11]
    movsd   144(%r12), %xmm8    # p_i     = q[7i+18]
    movsd   200(%r12), %xmm9    # p_{i+1} = q[7i+25]
    movsd   256(%r12), %xmm10   # p_{i+2} = q[7i+32]
    movsd   120(%r12), %xmm11   # u_i     = q[7i+15]
    movsd   176(%r12), %xmm12   # u_{i+1} = q[7i+22]
    movsd   152(%r12), %xmm13   # gamma_i = q[7i+19]

    # Delta p_i = |p_{i+1} - p_{i-1}|
    movsd   %xmm9, %xmm14       # xmm14 = p_{i+1}
    subsd   %xmm7, %xmm14       # xmm14 = p_{i+1} - p_{i-1}
    # abs: AND with 0x7FFFFFFFFFFFFFFF
    movq    $0x7FFFFFFFFFFFFFFF, %xmm15
    andpd   %xmm15, %xmm14      # xmm14 = |p_{i+1} - p_{i-1}| = Delta p_i

    # Compute |p_{i+2} - p_{i-2}|
    movsd   %xmm10, %xmm15      # xmm15 = p_{i+2}
    subsd   %xmm6, %xmm15       # xmm15 = p_{i+2} - p_{i-2}
    andpd   %xmm14, %xmm15      # Wait, xmm14 now holds Delta p_i (a positive value).
    # I need a mask register. Let me use a different approach.
    # Reload the mask:
    movq    $0x7FFFFFFFFFFFFFFF, %xmm16
    andpd   %xmm16, %xmm15      # xmm15 = |p_{i+2} - p_{i-2}|

    # max(eta, |p_{i+2} - p_{i-2}|)
    maxsd   %xmm0, %xmm15       # xmm15 = max(eta, |p_{i+2} - p_{i-2}|)

    # b_i = Delta p_i / max(eta, |p_{i+2} - p_{i-2}|)
    divsd   %xmm15, %xmm14      # xmm14 = b_i

    # a_i = max(0, min(1, (0.85 - b_i) / 0.10))
    movsd   %xmm2, %xmm16       # xmm16 = 0.85
    subsd   %xmm14, %xmm16      # xmm16 = 0.85 - b_i
    divsd   %xmm4, %xmm16       # xmm16 = (0.85 - b_i) / 0.10
    minsd   %xmm1, %xmm16       # xmm16 = min(1, ...)
    # max(0, ...)
    xorpd   %xmm17, %xmm17      # xmm17 = 0.0
    maxsd   %xmm17, %xmm16      # xmm16 = max(0, min(1, ...)) = a_i

    # Z_i = Delta p_i / (gamma_i * p_i)
    mulsd   %xmm8, %xmm17       # xmm17 = gamma_i * p_i
    movsd   %xmm14, %xmm18      # xmm18 = Delta p_i
    divsd   %xmm17, %xmm18      # xmm18 = Z_i

    # Check: u_{i+1} < u_i ?
    ucomisd %xmm11, %xmm12      # compare xmm12 (u_{i+1}) with xmm11 (u_i)
    setb    %al                 # al = 1 if u_{i+1} < u_i
    movzbl  %al, %rax

    # Compute candidate = min(1, (0.75 - Z_i) / 0.50)
    movsd   %xmm3, %xmm19       # xmm19 = 0.75
    subsd   %xmm18, %xmm19      # xmm19 = 0.75 - Z_i
    divsd   %xmm5, %xmm19       # xmm19 = (0.75 - Z_i) / 0.50
    minsd   %xmm1, %xmm19       # xmm19 = min(1, ...)

    # Compute max(a_i, candidate)
    movsd   %xmm16, %xmm20      # xmm20 = a_i
    maxsd   %xmm19, %xmm20      # xmm20 = max(a_i, candidate)

    # f_i = (u_{i+1} < u_i) ? max(a_i, candidate) : 1.0
    testq   %rax, %rax
    jnz     .Luse_max

    # u_{i+1} >= u_i, f_i = 1.0
    movsd   %xmm1, %xmm20       # xmm20 = 1.0
    jmp     .Lstore

.Luse_max:
    # xmm20 already = max(a_i, candidate)

.Lstore:
    # Store to flat[i]
    movsd   %xmm20, (,%r15,%rcx,8)

    incq    %rcx
    cmpq    %rbx, %rcx
    jl      .Lloop

.Ldone:
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size ni_flattening, .-ni_flattening

    .section .note.GNU-stack, "", @progbits
