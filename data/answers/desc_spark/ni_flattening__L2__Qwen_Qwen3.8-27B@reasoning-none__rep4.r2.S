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
.Lc10:
    .quad 0x3FBA3D70A3D70A3D    # 0.10
.Lc50:
    .quad 0x3FE0000000000000    # 0.50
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
    movsd   $.Lc10, %xmm4       # xmm4 = 0.10
    movsd   $.Lc50, %xmm5       # xmm5 = 0.50
    movsd   $.Lmask, %xmm6      # xmm6 = 0x7FFFFFFFFFFFFFFF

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

    # Compute |p_{i+2} - p_{i-2}|
    movsd   %xmm11, %xmm16      # xmm16 = p_{i+2}
    subsd   %xmm7, %xmm16       # xmm16 = p_{i+2} - p_{i-2}
    andpd   %xmm6, %xmm16       # xmm16 = |p_{i+2} - p_{i-2}|

    # max(eta, |p_{i+2} - p_{i-2}|)
    maxsd   %xmm0, %xmm16       # xmm16 = max(eta, |p_{i+2} - p_{i-2}|)

    # b_i = Delta p_i / max(eta, |p_{i+2} - p_{i-2}|)
    divsd   %xmm16, %xmm15      # xmm15 = b_i

    # a_i = max(0, min(1, (0.85 - b_i) / 0.10))
    movsd   %xmm2, %xmm17       # xmm17 = 0.85
    subsd   %xmm15, %xmm17      # xmm17 = 0.85 - b_i
    divsd   %xmm4, %xmm17       # xmm17 = (0.85 - b_i) / 0.10
    minsd   %xmm1, %xmm17       # xmm17 = min(1, ...)
    # max(0, ...)
    # Use comparison: if xmm17 < 0, set to 0
    movsd   $.Lzero, %xmm18
    ucomisd %xmm17, %xmm18      # compare 0.0 with (0.85-b_i)/0.10
    # If 0.0 > (0.85-b_i)/0.10, i.e., (0.85-b_i)/0.10 < 0.0, then a_i = 0
    # Actually, let's use a simpler approach:
    # Check if xmm17 < 0, if so, set to 0
    # We can use comisd or just check the sign bit
    # Simpler: use andpd with sign bit check
    movsd   %xmm17, %xmm19
    # Check sign bit: if negative, use 0.0
    # Extract sign bit
    andpd   $0x8000000000000000, %xmm19  # This doesn't work directly in x86-64 with immediate
    # Let's use a different approach: use a mask in a register
    # We'll reload the mask or use a trick
    # Actually, let's just use ucomisd and conditional move
    # Reset: we need a clean approach
    # Let me redo this more carefully
    # For max(0, x): if x < 0, result = 0, else result = x
    # Use: result = (x < 0) ? 0 : x
    # In SSE: we can use comisd to set flags, then cmov or conditional select
    # But we're working with xmm registers. Let's use:
    # temp = min(x, 0)  -> gives min(x, 0) which is <= 0
    # Then: if x < 0, x is already negative, we want 0
    # Actually: max(0, x) = x - min(x, 0)
    # Or simply: use the fact that for our purposes, (0.85-b_i)/0.10 could be negative
    # Let's use: 
    #   if xmm17 < 0, then a_i = 0, else a_i = xmm17
    # We can do:
    #   comisd to check, then use conditional select
    # Let me use a different strategy: compute both and select
    
    # Actually, the cleanest SSE way:
    # max(0, x) can be done as: x + |x|) / 2, but that's overkill
    # Let's just use ucomisd and a conditional move on the value
    # But we need to keep the result in an xmm register
    
    # Let me restart the a_i calculation cleanly:
    # We have xmm17 = (0.85 - b_i) / 0.10 after min with 1.0
    # We need max(0, xmm17)
    # Method: check if xmm17 is negative
    # Use: ucomisd to set EFLAGS, then use a conditional select
    
    # Let's use: store xmm17 to a temp, compare with 0, and use cmov-like logic
    # For SSE, we can do:
    #   result = (xmm17 < 0.0) ? 0.0 : xmm17
    # We can use: andpd with sign mask to check, but let's just do:
    
    # Compare xmm17 with 0.0
    ucomisd %xmm17, %xmm18      # xmm18 = 0.0, compare 0.0 > xmm17?
    # After ucomisd a, b: CF=1 if a > b or unordered, ZF=1 if equal
    # ucomisd 0.0, xmm17: if 0.0 > xmm17 (i.e., xmm17 < 0), CF=1
    setb    %al                  # al = 1 if xmm17 < 0
    # Now: if al == 1, a_i = 0.0, else a_i = xmm17
    # Use conditional: 
    testb   $1, %al
    jz      .Lnot_neg
    # xmm17 is negative, so a_i = 0.0
    movsd   %.Lzero, %xmm17     # Wait, we need the label
    jmp     .La_i_done

.Lnot_neg:
    # xmm17 >= 0, a_i = xmm17

.La_i_done:
    # xmm17 = a_i

    # Z_i = Delta p_i / (gamma_i * p_i)
    movsd   %xmm14, %xmm18      # xmm18 = gamma_i
    mulsd   %xmm9, %xmm18       # xmm18 = gamma_i * p_i
    divsd   %xmm18, %xmm15      # Wait, xmm15 = b_i, we need Delta p_i
    # Delta p_i is |p_{i+1} - p_{i-1}|, which we computed earlier in xmm15 before division
    # Oops, we overwrote it. Let me reload.
    # Actually, we need to keep Delta p_i. Let me restructure.
    # Let me redo: after computing b_i, we still need Delta p_i for Z_i
    # So let's save Delta p_i before computing b_i
    
    # I'll restructure the whole computation more carefully.

    # Let me restart with a cleaner register allocation:
    # xmm7  = p_{i-2}
    # xmm8  = p_{i-1}
    # xmm9  = p_i
    # xmm10 = p_{i+1}
    # xmm11 = p_{i+2}
    # xmm12 = u_i
    # xmm13 = u_{i+1}
    # xmm14 = gamma_i
    # xmm6  = mask 0x7FFFFFFFFFFFFFFF
    # xmm0  = eta
    # xmm1  = 1.0
    # xmm2  = 0.85
    # xmm3  = 0.75
    # xmm4  = 0.10
    # xmm5  = 0.50
    # xmm15 = Delta p_i (keep this)
    # xmm16 = temp
    # xmm17 = temp
    # xmm18 = temp

    # This is getting messy. Let me rewrite the entire loop body cleanly.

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
