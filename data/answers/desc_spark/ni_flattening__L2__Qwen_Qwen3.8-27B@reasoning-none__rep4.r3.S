# ni_flattening: x86-64 SSE2 implementation
# System V AMD64 ABI:
#   %rdi = n (long)
#   %rsi = q (const double*)
#   %rdx = flat (double*)
#
# Each cell i (0..n-1) reads from q:
#   The cell index in the array is j = i+2
#   q stores 7 doubles per cell: density, x-vel, y-vel, z-vel, pressure, gamma, internal energy
#   value v of cell j is at q[7*j + v]
#
# For cell i:
#   j = i + 2
#   p_i     = q[7*(i+2) + 4]
#   u_i     = q[7*(i+2) + 1]
#   gamma_i = q[7*(i+2) + 5]
#   p_{i-1} = q[7*(i+1) + 4]
#   p_{i+1} = q[7*(i+3) + 4]
#   u_{i+1} = q[7*(i+3) + 1]
#   p_{i-2} = q[7*i + 4]
#   p_{i+2} = q[7*(i+4) + 4]
#
# Offsets from base &q[7*i] (byte offsets):
#   p_{i-2}: q[7i+4]   -> 32
#   p_{i-1}: q[7i+11]  -> 88
#   p_i:     q[7i+18]  -> 144
#   u_i:     q[7i+15]  -> 120
#   gamma_i: q[7i+19]  -> 152
#   p_{i+1}: q[7i+25]  -> 200
#   u_{i+1}: q[7i+22]  -> 176
#   p_{i+2}: q[7i+32]  -> 256

    .section .rodata
    .align 8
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
.Lmask:
    .quad 0x7FFFFFFFFFFFFFFF    # sign mask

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
    movsd   $.Lmask, %xmm6      # xmm6 = 0x7FFFFFFFFFFFFFFF (sign mask)

    testq   %rbx, %rbx
    jle     .Ldone

    xorl    %ecx, %ecx          # ecx = i = 0

.Lloop:
    # Compute r12 = q + 56*i
    leaq    (%r14), %r12
    leaq    0(,%rcx,8), %r13
    imulq   $7, %r13, %r13
    shlq    $3, %r13
    addq    %r13, %r12

    # Load values
    movsd   32(%r12),  %xmm7    # p_{i-2} = q[7i+4]
    movsd   88(%r12),  %xmm8    # p_{i-1} = q[7i+11]
    movsd   144(%r12), %xmm9    # p_i     = q[7i+18]
    movsd   200(%r12), %xmm10   # p_{i+1} = q[7i+25]
    movsd   256(%r12), %xmm11   # p_{i+2} = q[7i+32]
    movsd   120(%r12), %xmm12   # u_i     = q[7i+15]
    movsd   176(%r12), %xmm13   # u_{i+1} = q[7i+22]
    movsd   152(%r12), %xmm14   # gamma_i = q[7i+19]

    # Delta p_i = |p_{i+1} - p_{i-1}|
    movsd   %xmm10, %xmm15      # xmm15 = p_{i+1}
    subsd   %xmm8, %xmm15       # xmm15 = p_{i+1} - p_{i-1}
    andpd   %xmm6, %xmm15       # xmm15 = |p_{i+1} - p_{i-1}| = Delta p_i

    # Keep a copy of Delta p_i for later use
    movsd   %xmm15, %xmm16      # xmm16 = Delta p_i (saved copy)

    # Compute |p_{i+2} - p_{i-2}|
    movsd   %xmm11, %xmm17      # xmm17 = p_{i+2}
    subsd   %xmm7, %xmm17       # xmm17 = p_{i+2} - p_{i-2}
    andpd   %xmm6, %xmm17       # xmm17 = |p_{i+2} - p_{i-2}|

    # max(eta, |p_{i+2} - p_{i-2}|)
    maxsd   %xmm0, %xmm17       # xmm17 = max(eta, |p_{i+2} - p_{i-2}|)

    # b_i = Delta p_i / max(eta, |p_{i+2} - p_{i-2}|)
    divsd   %xmm17, %xmm16      # xmm16 = b_i

    # a_i = max(0, min(1, (0.85 - b_i) / 0.10))
    # First: (0.85 - b_i)
    movsd   %xmm2, %xmm18       # xmm18 = 0.85
    subsd   %xmm16, %xmm18      # xmm18 = 0.85 - b_i

    # Divide by 0.10: multiply by 10.0
    # 0.10 = 1/10, so dividing by 0.10 = multiplying by 10
    # But let's just do it properly with division
    # Actually, (0.85 - b_i) / (0.85 - 0.75) = (0.85 - b_i) / 0.10
    # We can use: xmm18 = (0.85 - b_i) / 0.10
    # Let's load 0.10 as a constant or compute it
    # 0.10 in double: 0x3FBA3D70A3D70A3D
    # Let me load it inline
    movsd   $.Lc10, %xmm19
    divsd   %xmm19, %xmm18      # xmm18 = (0.85 - b_i) / 0.10

    # min(1, xmm18)
    minsd   %xmm1, %xmm18       # xmm18 = min(1, (0.85 - b_i) / 0.10)

    # max(0, xmm18)
    # If xmm18 < 0, result = 0, else result = xmm18
    ucomisd %xmm18, %xmm1      # compare 1.0 with xmm18... no, compare 0.0 with xmm18
    # Actually, let's use a cleaner approach:
    # max(0, x) = x if x >= 0, else 0
    # Use: check sign bit via ucomisd with 0.0
    movsd   $.Lzero, %xmm19
    ucomisd %xmm18, %xmm19      # compare 0.0 with xmm18
    # If CF=1 (0.0 > xmm18, i.e., xmm18 < 0), use 0.0
    # If CF=0 and ZF=0 (0.0 < xmm18, i.e., xmm18 > 0), use xmm18
    # If ZF=1 (equal), either is fine (0.0)
    jbe     .La_is_zero         # If xmm18 <= 0.0, a_i = 0.0
    # xmm18 > 0.0, a_i = xmm18
    jmp     .La_i_done

.La_is_zero:
    movsd   $.Lzero, %xmm18     # a_i = 0.0

.La_i_done:
    # xmm18 = a_i

    # Z_i = Delta p_i / (gamma_i * p_i)
    movsd   %xmm14, %xmm19      # xmm19 = gamma_i
    mulsd   %xmm9, %xmm19       # xmm19 = gamma_i * p_i
    divsd   %xmm19, %xmm15      # xmm15 = Z_i (using saved Delta p_i)

    # min(1, (0.75 - Z_i) / (0.75 - 0.25)) = min(1, (0.75 - Z_i) / 0.50)
    # First: 0.75 - Z_i
    movsd   %xmm3, %xmm20       # xmm20 = 0.75
    subsd   %xmm15, %xmm20      # xmm20 = 0.75 - Z_i

    # Divide by 0.50: multiply by 2.0
    # (0.75 - Z_i) / 0.50 = (0.75 - Z_i) * 2.0
    # Let's use division for clarity
    # 0.50 = 1/2, so dividing by 0.50 = multiplying by 2
    # But let's just do it with a constant
    movsd   $.Lc50, %xmm19
    divsd   %xmm19, %xmm20      # xmm20 = (0.75 - Z_i) / 0.50

    # min(1, xmm20)
    minsd   %xmm1, %xmm20       # xmm20 = min(1, (0.75 - Z_i) / 0.50)

    # Check: u_{i+1} < u_i ?
    # If true, f_i = max(a_i, min(1, (0.75 - Z_i) / 0.50))
    # If false, f_i = 1
    ucomisd %xmm13, %xmm12      # compare u_i with u_{i+1}
    # If CF=1 (u_i > u_{i+1}, i.e., u_{i+1} < u_i), then f_i = max(a_i, xmm20)
    # Otherwise, f_i = 1.0
    jbe     .Lf_is_one          # If u_i <= u_{i+1}, f_i = 1.0
    # u_{i+1} < u_i, f_i = max(a_i, xmm20)
    maxsd   %xmm18, %xmm20      # xmm20 = max(a_i, min(1, (0.75 - Z_i) / 0.50)) = f_i
    jmp     .Lf_done

.Lf_is_one:
    movsd   %.Lone, %xmm20      # Wait, need to use proper label
    # Let me fix: use $.Lone
    # Actually, I already have xmm1 = 1.0, let me use that
    movsd   %xmm1, %xmm20       # f_i = 1.0

.Lf_done:
    # Store f_i to flat[i]
    movsd   %xmm20, 0(%r15,%rcx,8)

    # Increment i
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

    # Add the missing constants
    .section .rodata
    .Lc10:
    .quad 0x3FBA3D70A3D70A3D    # 0.10
    .Lc50:
    .quad 0x3FE0000000000000    # 0.50

    .section .note.GNU-stack, "", @progbits
