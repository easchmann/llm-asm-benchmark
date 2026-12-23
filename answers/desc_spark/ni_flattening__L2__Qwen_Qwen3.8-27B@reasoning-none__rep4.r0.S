# ni_flattening: x86-64 SSE2/AVX implementation
# System V AMD64 ABI:
#   %rdi = n (long)
#   %rsi = q (const double*)
#   %rdx = flat (double*)
#
# Each cell i (0..n-1) reads:
#   p_{i-2} = q[7*(i)   + 4]
#   p_{i-1} = q[7*(i+1) + 4]
#   p_i     = q[7*(i+2) + 4]
#   p_{i+1} = q[7*(i+3) + 4]
#   p_{i+2} = q[7*(i+4) + 4]
#   u_i     = q[7*(i+2) + 1]
#   u_{i+1} = q[7*(i+3) + 1]
#   gamma_i = q[7*(i+2) + 5]

    .section .rodata
.Leta:
    .quad 1e-99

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

    # Constants in XMM registers
    movsd   $.Leta, %xmm0       # xmm0 = eta = 1e-99
    movsd   $1.0, %xmm1         # xmm1 = 1.0
    movsd   $.Lzero, %xmm2      # will load below
    movq    $0x3FEC147AE147AE14, %xmm2   # 0.85 in double
    movsd   $.Lzero, %xmm3      # will load below
    movq    $0x3FE921FB54442D18, %xmm3   # 0.75 in double

    # Pre-compute constants:
    # denom_b = 0.85 - 0.75 = 0.10
    # denom_z = 0.75 - 0.25 = 0.50
    movsd   $.Ldenom_b, %xmm4   # 0.10
    movsd   $.Ldenom_z, %xmm5   # 0.50

    testq   %rbx, %rbx
    jle     .Ldone

    xorl    %ecx, %ecx          # ecx = i = 0

.Lloop:
    # Compute base index for cell i: offset in q for cell i is 7*(i+2)
    # We need:
    #   p_{i-2} at q[7*i + 4]
    #   p_{i-1} at q[7*i + 11]
    #   p_i     at q[7*i + 18]
    #   p_{i+1} at q[7*i + 25]
    #   p_{i+2} at q[7*i + 32]
    #   u_i     at q[7*i + 19]
    #   u_{i+1} at q[7*i + 26]
    #   gamma_i at q[7*i + 23]

    # r12 = &q[7*ecx]
    leaq    (,%rcx,7), %r12
    addq    %r14, %r12

    # Load values
    movsd   4(%r12), %xmm6      # p_{i-2}
    movsd   11(%r12), %xmm7     # p_{i-1}
    movsd   18(%r12), %xmm8     # p_i
    movsd   25(%r12), %xmm9     # p_{i+1}
    movsd   32(%r12), %xmm10    # p_{i+2}
    movsd   19(%r12), %xmm11    # u_i
    movsd   26(%r12), %xmm12    # u_{i+1}
    movsd   23(%r12), %xmm13    # gamma_i

    # Delta p_i = |p_{i+1} - p_{i-1}|
    # tmp = p_{i+1} - p_{i-1}
    movsd   %xmm9, %xmm14       # xmm14 = p_{i+1}
    subsd   %xmm7, %xmm14       # xmm14 = p_{i+1} - p_{i-1}
    # abs: clear sign bit
    andpd   %xmm14, %xmm14      # this doesn't work for abs; use mask

    # Better: use a sign-mask
    movq    $0x7FFFFFFFFFFFFFFF, %xmm14  # mask for sign
    # Actually, let's use a proper approach:
    # For abs, we can use: xor sign bit
    # Let me redo this more carefully.

    # Let me restructure. I'll use temporary registers more carefully.
    # Save constants:
    #   %xmm0 = eta
    #   %xmm1 = 1.0
    #   %xmm2 = 0.85
    #   %xmm3 = 0.75
    #   %xmm4 = 0.10
    #   %xmm5 = 0.50

    # Compute dp1 = p_{i+1} - p_{i-1}
    movsd   %xmm9, %xmm14       # xmm14 = p_{i+1}
    subsd   %xmm7, %xmm14       # xmm14 = p_{i+1} - p_{i-1}
    # abs(xmm14): clear sign bit
    movq    $0x7FFFFFFFFFFFFFFF, %xmm15
    andpd   %xmm15, %xmm14      # xmm14 = |p_{i+1} - p_{i-1}| = Delta p_i

    # Compute dp2 = p_{i+2} - p_{i-2}
    movsd   %xmm10, %xmm15
    subsd   %xmm6, %xmm15       # xmm15 = p_{i+2} - p_{i-2}
    # abs(xmm15)
    movq    $0x7FFFFFFFFFFFFFFF, %xmm16
    andpd   %xmm16, %xmm15      # xmm15 = |p_{i+2} - p_{i-2}|

    # max(eta, |p_{i+2} - p_{i-2}|)
    maxsd   %xmm0, %xmm15       # xmm15 = max(eta, |dp2|)

    # b_i = Delta p_i / max(eta, |dp2|)
    divsd   %xmm15, %xmm14      # xmm14 = b_i

    # a_i = max(0, min(1, (0.85 - b_i) / 0.10))
    # numerator = 0.85 - b_i
    movsd   %xmm2, %xmm16       # xmm16 = 0.85
    subsd   %xmm14, %xmm16      # xmm16 = 0.85 - b_i
    # divide by 0.10
    divsd   %xmm4, %xmm16       # xmm16 = (0.85 - b_i) / 0.10
    # min(1, xmm16)
    minsd   %xmm1, %xmm16       # xmm16 = min(1, ...)
    # max(0, xmm16)
    maxsd   %xmm5, %xmm16       # wait, xmm5 is 0.50, not 0.0
    # I need 0.0. Let me use a different approach.

    # Let me reload 0.0 properly
    movq    $0, %xmm17          # xmm17 = 0.0
    maxsd   %xmm17, %xmm16      # xmm16 = max(0, min(1, ...)) = a_i

    # Z_i = Delta p_i / (gamma_i * p_i)
    # denom = gamma_i * p_i
    mulsd   %xmm8, %xmm17       # xmm17 = gamma_i * p_i
    # Z_i = Delta p_i / (gamma_i * p_i)
    movsd   %xmm14, %xmm18
    divsd   %xmm17, %xmm18      # xmm18 = Z_i

    # Check: u_{i+1} < u_i ?
    # Compare u_{i+1} < u_i
    ucomisd %xmm11, %xmm12      # compares xmm12 (u_{i+1}) with xmm11 (u_i)
    # If u_{i+1} < u_i, then CF=0, ZF=0, PF=0
    # If u_{i+1} >= u_i, then CF=1
    # Set flag based on u_{i+1} < u_i
    # We want: if u_{i+1} < u_i, then f_i = max(a_i, min(1, (0.75 - Z_i)/0.50))
    #           else f_i = 1

    # Compute candidate = min(1, (0.75 - Z_i) / 0.50)
    # numerator = 0.75 - Z_i
    movsd   %xmm3, %xmm19       # xmm19 = 0.75
    subsd   %xmm18, %xmm19      # xmm19 = 0.75 - Z_i
    # divide by 0.50
    divsd   %xmm5, %xmm19       # xmm19 = (0.75 - Z_i) / 0.50
    # min(1, xmm19)
    minsd   %xmm1, %xmm19       # xmm19 = min(1, ...)

    # Now check u_{i+1} < u_i
    # ucomisd %xmm11, %xmm12 sets flags based on xmm12 - xmm11
    # If xmm12 < xmm11 (i.e., u_{i+1} < u_i), then CF=0, ZF=0, PF=0
    # We can use setb (sets if CF=0 and ZF=0, i.e., unsigned less than, which for float is <)
    # Actually for ucomisd:
    #   xmm12 < xmm11 => CF=0, ZF=0, PF=0
    #   xmm12 = xmm11 => CF=0, ZF=1, PF=0
    #   xmm12 > xmm11 => CF=1, ZF=0, PF=0
    #   unordered    => CF=1, ZF=1, PF=1
    # So "less than" is CF=0 and ZF=0.
    # setb sets AL=1 if CF=0 and ZF=0 (for unsigned). Yes, that works.

    movzbl  %al, %rax           # clear upper bits, will set below
    setb    %al                 # al = 1 if u_{i+1} < u_i
    movzbl  %al, %rax

    # If u_{i+1} < u_i: f_i = max(a_i, candidate)
    # Else: f_i = 1.0

    # Compute max(a_i, candidate)
    movsd   %xmm16, %xmm20      # xmm20 = a_i
    maxsd   %xmm19, %xmm20      # xmm20 = max(a_i, candidate)

    # f_i = (u_{i+1} < u_i) ? max(a_i, candidate) : 1.0
    # Use cmov or blend
    # Let's use: if flag, use xmm20, else use 1.0
    # We can do: f = flag * xmm20 + (1-flag) * 1.0, but that's messy.
    # Alternative: just use conditional move via a scalar approach.

    # Let me just use: if u_{i+1} < u_i, f = max(a_i, cand), else f = 1.0
    # We already computed both. Use a branch or cmov.
    # Since we have the flag in %rax (0 or 1), we can:
    #   f = xmm20 if flag else xmm1
    # Use a blend or just a jump.

    # Simple: use a jump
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

# Constants in rodata
    .section .rodata
.Lzero:
    .quad 0
.Ldenom_b:
    .quad 0x3FBA3D70A3D70A3D    # 0.10
.Ldenom_z:
    .quad 0x3FE0000000000000    # 0.50

    .section .note.GNU-stack, "", @progbits
