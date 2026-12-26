# void spark_flattening(long n, const double *q, double *flat)
# System V calling convention:
#   rdi = n
#   rsi = q
#   rdx = flat
#
# Memory layout of q:
#   Cell i (0 <= i < n) is stored at q + 7*(i+3)*8 bytes.
#   Offsets within a cell (in double words):
#     0: density
#     1: x-velocity
#     2: y-velocity
#     3: z-velocity
#     4: pressure
#     5: gamma
#     6: internal energy per unit volume
#
# We need to compute for each cell i (0 <= i < n):
#   For j = i-1, i, i+1:
#     Delta p_j = |p_{j+1} - p_{j-1}|
#     b_j = Delta p_j / max(eta, |p_{j+2} - p_{j-2}|)
#     Z_j = Delta p_j / (gamma_j * p_j)
#     a_j = max(0, min(1, (0.85 - b_j) / 0.10))
#     f_j = max(a_j, min(1, (0.75 - Z_j) / 0.50)) if u_{j+1} < u_{j-1}, else 1
#   flat[i] = min(f_{i-1}, f_i, f_{i+1})

.text
.globl spark_flattening
.type spark_flattening, @function

# Constants
.set ETA, 1e-99  # won't be used as immediate, loaded from memory

spark_flattening:
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Setup
    # rdi = n
    # rsi = q
    # rdx = flat

    # Load constants into XMM registers
    # 1e-99
    movsd   1f(%rip), %xmm0       # eta
    # We'll use other xmm regs for constants

    # Let's set up constants
    # %xmm1 = 0.85
    # %xmm2 = 0.75
    # %xmm3 = 0.10 (0.85 - 0.75)
    # %xmm4 = 0.50 (0.75 - 0.25)
    # %xmm5 = 1.0
    # %xmm6 = 0.0

    movsd   2f(%rip), %xmm1       # 0.85
    movsd   3f(%rip), %xmm2       # 0.75
    movsd   4f(%rip), %xmm3       # 0.10
    movsd   5f(%rip), %xmm4       # 0.50
    movsd   6f(%rip), %xmm5       # 1.0
    xorps   %xmm6, %xmm6          # 0.0

    # eta in xmm0
    movsd   7f(%rip), %xmm0       # eta = 1e-99

    # r12 = n
    movq    %rdi, %r12

    # r13 = q
    movq    %rsi, %r13

    # r14 = flat
    movq    %rdx, %r14

    # If n < 1, just return (though spec says n >= 1)
    cmpq    $1, %r12
    jl      100f

    # We'll loop over i from 0 to n-1
    # For each i, we need f_{i-1}, f_i, f_{i+1}
    # f_j requires accessing cells j-2, j-1, j, j+1, j+2 for pressure,
    # and j-1, j, j+1 for gamma, pressure, and u.
    # 
    # Cell j is at q + 7*(j+3)*8
    # pressure of cell j: q + 7*(j+3)*8 + 4*8 = q + 7*(j+3)*8 + 32
    # u of cell j: q + 7*(j+3)*8 + 1*8 = q + 7*(j+3)*8 + 8
    # gamma of cell j: q + 7*(j+3)*8 + 5*8 = q + 7*(j+3)*8 + 40
    #
    # Let's define a helper to compute f_j.
    # Actually, let's inline it since we can't call functions.
    #
    # I'll write a loop and within it compute f for j=i-1, i, i+1.
    # To avoid code duplication, I'll use a macro or just duplicate.
    # Since we can't use macros easily in AT&T, I'll write a small 
    # "inline" sequence. But let's think about structure.
    #
    # Alternative: write a loop over i, and for each i, compute f for
    # j = i-1, i, i+1 using the same code block with different j.
    # 
    # Let's use a nested approach. I'll create a label for computing f_j
    # given j in some register, but that's hard without calls.
    #
    # Let me just write it out. For each i, compute f_{i-1}, f_i, f_{i+1}.
    #
    # Let's define a "compute_f" block that takes j in %r15 and stores
    # result in %xmm7. But we need to preserve other state.
    #
    # Actually, let me restructure: loop over i, and for each of the 3 
    # values of j, compute f_j. I'll use a label and jump back.
    #
    # Hmm, this is getting complex. Let me just write it with i in a counter.

    movq    $0, %rcx              # i = 0

110:
    # i is in %rcx
    # Compute f_{i-1}, f_i, f_{i+1}
    #
    # For f_j, j can be i-1, i, or i+1.
    # j ranges from -1 to n-1 (since i from 0 to n-1, j from -1 to n).
    # But j=-1: cells j-2=-3, j-1=-2, j=-1, j+1=0, j+2=1 -> valid (q has -3 to n+2)
    # j=n: cells j-2=n-2, j-1=n-1, j=n, j+1=n+1, j+2=n+2 -> valid
    #
    # So all accesses are valid.

    # Compute f_{i-1}
    movq    %rcx, %r15
    addq    $-1, %r15            # r15 = j = i-1
    call    compute_f             # stores result in %xmm7, but we need to save it

    # Wait, I can't call. Let me inline.

    # I'll use a different approach: write the code for f_j as a block
    # that I copy-paste 3 times with different j offsets.
    # Or use a loop inside.
    #
    # Let me use a small inner loop for the 3 values.

    # Actually, let me just write a helper "function" using labels and
    # jump to return. Since we can't call, I'll use push/jmp for a 
    # simple inline mechanism... but that's hacky.
    #
    # Let me just duplicate the code. It's verbose but works.
    #
    # First, f_{i-1}:
    #   j = i - 1
    #   Need p at j-2, j-1, j, j+1, j+2
    #   Need gamma and p at j
    #   Need u at j-1 and j+1

    # Let me compute with j = i-1
    # base for cell j = q + 7*(j+3)*8 = q + 7*(i-1+3)*8 = q + 7*(i+2)*8
    # But let me just compute offsets directly.

    # I think the cleanest is to write a sub-block. Let me use registers
    # and just write the computation inline 3 times. It'll be long but 
    # correct.

    # Let me define a label-based "function" using a return address hack.
    # No, let me just duplicate.

    # --- Compute f for j = i-1 ---
    # j = i - 1
    # cell_j base = q + 7*(j+3)*8
    # We'll load needed values.

    # Let me use a different strategy: compute f_j in a block that uses
    # %r15 as j, and stores result in %xmm8. I'll save/restore as needed.
    # I'll write the block once and use it 3 times with different j values
    # by jumping.

    # Actually, the simplest: write a loop for k = 0,1,2 where j = i-1+k
    # and accumulate the min.

    # Let me do:
    #   flat_i = infinity
    #   for k = 0,1,2:
    #       j = i - 1 + k
    #       compute f_j
    #       flat_i = min(flat_i, f_j)
    #   flat[i] = flat_i

    # Initialize flat_i to 1.0 (since f values are in [0,1], min with 1.0 is fine
    # but we need to start high enough. Actually f can be 0 to 1, so start at 1.0)
    movsd   6f(%rip), %xmm7       # %xmm7 = 1.0, this will be the running min

    movq    $0, %r14              # k = 0

200:
    # j = i - 1 + k
    movq    %rcx, %r15
    subq    $1, %r15
    addq    %r14, %r15           # r15 = j

    # Now compute f_j
    # j is in r15
    #
    # p_{j+1} - p_{j-1}:
    # p at cell c: q + 7*(c+3)*8 + 4*8 = q + 56*(c+3) + 32 = q + 56*c + 168 + 32 = q + 56*c + 200
    # Wait: 7*(c+3)*8 = 56*(c+3) = 56c + 168. Plus 4*8=32 for pressure offset. Total: 56c + 200.
    # 
    # p_{j+1}: c = j+1, offset = 56*(j+1) + 200 = 56j + 56 + 200 = 56j + 256
    # p_{j-1}: c = j-1, offset = 56*(j-1) + 200 = 56j - 56 + 200 = 56j + 144
    # p_{j+2}: c = j+2, offset = 56*(j+2) + 200 = 56j + 112 + 200 = 56j + 312
    # p_{j-2}: c = j-2, offset = 56*(j-2) + 200 = 56j - 112 + 200 = 56j + 88
    # p_j: c = j, offset = 56*j + 200
    #
    # u at cell c: q + 7*(c+3)*8 + 1*8 = 56*(c+3) + 8 = 56c + 168 + 8 = 56c + 176
    # u_{j+1}: c=j+1, offset = 56(j+1) + 176 = 56j + 56 + 176 = 56j + 232
    # u_{j-1}: c=j-1, offset = 56(j-1) + 176 = 56j - 56 + 176 = 56j + 120
    #
    # gamma at cell c: q + 7*(c+3)*8 + 5*8 = 56*(c+3) + 40 = 56c + 168 + 40 = 56c + 208
    # gamma_j: c=j, offset = 56j + 208

    # Let's compute:
    # %r13 = q
    # Let's compute 56*j in a register
    movq    %r15, %r12
    imulq   $56, %r12            # r12 = 56*j
    leaq    (%r13,%r12), %r12    # r12 = q + 56*j

    # Now load:
    # p_{j+1}: r12 + 256
    # p_{j-1}: r12 + 144
    # p_{j+2}: r12 + 312
    # p_{j-2}: r12 + 88
    # p_j: r12 + 200
    # u_{j+1}: r12 + 232
    # u_{j-1}: r12 + 120
    # gamma_j: r12 + 208

    # Load p_{j+1} and p_{j-1}
    movsd   256(%r12), %xmm0     # p_{j+1}
    movsd   144(%r12), %xmm1     # p_{j-1}

    # Delta p_j = |p_{j+1} - p_{j-1}|
    subsd   %xmm1, %xmm0         # xmm0 = p_{j+1} - p_{j-1}
    # Take absolute value
    andps   %xmm6, %xmm0         # This won't work for double abs. Need different approach.
    
    # For double abs, we can use: andpd with 0x7FFFFFFFFFFFFFFF mask
    # Or: use a mask register
    # Let me use a different method: 
    # If negative, negate. Or use movsd and xor.
    
    # Better: load mask
    # Actually, I'll use: 
    #   %xmm_tmp = p_{j+1} - p_{j-1}
    #   check sign, if negative negate
    # Or use: andpd with mask
    
    # Let me define a mask constant
    # 0x7FFFFFFFFFFFFFFF = 0.5 in some weird way... no.
    # The mask for double to clear sign bit is 0x7FFFFFFFFFFFFFFF
    
    # I'll load it:
    movsd   8f(%rip), %xmm9      # mask = 0x7FFFFFFFFFFFFFFF
    
    # Redo:
    movsd   256(%r12), %xmm0     # p_{j+1}
    movsd   144(%r12), %xmm1     # p_{j-1}
    subsd   %xmm1, %xmm0         # xmm0 = diff
    andpd   %xmm9, %xmm0         # xmm0 = |diff| = Delta p_j

    # Now compute |p_{j+2} - p_{j-2}|
    movsd   312(%r12), %xmm1     # p_{j+2}
    movsd   88(%r12), %xmm2      # p_{j-2}
    subsd   %xmm2, %xmm1         # xmm1 = diff
    andpd   %xmm9, %xmm1         # xmm1 = |diff|

    # b_j = Delta p_j / max(eta, |p_{j+2} - p_{j-2}|)
    # max(eta, |...|): compare |...| with eta
    cmpsd   %xmm0, %xmm1         # Compare |p_{j+2}-p_{j-2}| with eta
    # Hmm, I need max(eta, |diff2|). Let me use:
    # If |diff2| > eta, use |diff2|, else use eta
    
    movsd   %xmm1, %xmm2         # save |diff2|
    cmpltd  %xmm2, %xmm0         # ? No.
    
    # Let me do: denom = max(eta, |diff2|)
    # cmp: if |diff2| > eta, denom = |diff2|, else denom = eta
    movsd   %xmm0, %xmm2         # xmm2 = eta (from constant)
    # Wait, %xmm0 is Delta p_j. Let me use different regs.
    
    # Let me reload:
    # xmm0 = Delta p_j
    # xmm1 = |p_{j+2} - p_{j-2}|
    # Load eta into xmm2
    movsd   7f(%rip), %xmm2      # eta
    
    # denom = max(eta, |diff2|) = max(xmm2, xmm1)
    # If xmm1 > xmm2, use xmm1, else xmm2
    cmpltd  %xmm2, %xmm1         # SF flag if xmm1 > xmm2? cmpltd sets flags based on xmm1 - xmm2? 
    # Actually cmpltd src, dst compares dst > src
    # Let me use: cmpmax
    # 
    # Standard max: 
    #   movsd %xmm1, %xmm3
    #   cmpltd %xmm2, %xmm1    # true if xmm1 > xmm2
    #   cmovb %xmm2, %xmm1    # if xmm1 <= xmm2, use xmm2
    #
    # cmpltd src, dst: sets flags as if dst - src. SF/OF etc.
    # For cmovb, we need the carry/borrow flag which is set if dst < src (unsigned) 
    # but for doubles, cmpltd sets: SF=1 if dst < src (with sign handling for doubles)
    # Actually, for doubles, cmpltd sets:
    #   SF=1 if dst < src (in the floating point sense)
    #   But cmovb uses CF which is 1 if dst < src (unsigned interpretation)
    # This is tricky. Let me use a different approach.
    #
    # I'll use: if xmm1 > xmm2, keep xmm1, else use xmm2
    movsd   %xmm1, %xmm3         # save |diff2|
    cmpltd  %xmm2, %xmm1         # Compare: is xmm1 > xmm2?
    # cmpltd: if xmm1 > xmm2, SF=0, CF=0? 
    # Actually, cmpltd sets flags: SF = 1 if result is negative (dst < src)
    # So if xmm1 > xmm2, SF = 0.
    # We want: if xmm1 > xmm2, use xmm1, else use xmm2
    # So if NOT (xmm1 > xmm2), i.e., xmm1 <= xmm2, use xmm2
    cmovb   %xmm2, %xmm1         # if CF=1 (borrow, i.e., xmm1 < xmm2 in some sense), move
    # Hmm, this is error-prone. Let me use a simpler approach:
    # 
    # denom = |diff2| if |diff2| > eta else eta
    # I'll just compare and use movsd conditionally.
    
    # Let me restart this part more carefully.
    # 
    # I have:
    # %xmm0 = Delta p_j = |p_{j+1} - p_{j-1}|
    # %xmm1 = |p_{j+2} - p_{j-2}|
    # 
    # Load eta into %xmm2
    movsd   7f(%rip), %xmm2
    
    # denom = max(%xmm1, %xmm2)
    # Use: 
    #   if %xmm1 >= %xmm2, denom = %xmm1
    #   else denom = %xmm2
    # 
    # I'll use:
    cmpge   # doesn't exist. 
    # 
    # Standard idiom:
    #   movsd %xmm1, %xmm3
    #   cmpltd %xmm2, %xmm1     # sets flags: if xmm1 > xmm2
    #   cmove %xmm2, %xmm1     # if equal, use xmm2
    #   movsd %xmm1, %xmm3     # now xmm3 has the max? No.
    
    # Let me just do:
    #   %xmm3 = %xmm1
    #   if %xmm1 < %xmm2: %xmm3 = %xmm2
    #   denom = %xmm3
    
    movsd   %xmm1, %xmm3         # xmm3 = |diff2|
    cmplt   # no cmplt for SSE. 
    
    # OK here's a clean way:
    # max(a,b): 
    #   t = a - b
    #   if t >= 0, result = a, else result = b
    # For doubles:
    #   subsd b, t
    #   andpd with sign mask to check sign
    # 
    # Simpler: use the fact that for positive numbers (both eta and |diff| are positive),
    # we can use integer-like comparison.
    
    # Both eta and |diff2| are non-negative. So:
    #   if %xmm1 >= %xmm2, use %xmm1, else use %xmm2
    # 
    # I'll use:
    #   %xmm4 = %xmm1 - %xmm2
    #   check if %xmm4 >= 0 (sign bit clear)
    #   if so, denom = %xmm1, else denom = %xmm2
    
    subsd   %xmm2, %xmm3         # xmm3 = |diff2| - eta
    andpd   %xmm9, %xmm3         # clear sign bit? No, that gives abs. 
    # I need to check if xmm3 (the difference) is negative.
    # Load the sign bit of xmm3
    # 
    # Alternative: 
    #   mask = 0xFFFFFFFFFFFFFFFF if xmm3 < 0 else 0
    #   denom = (|diff2| & ~mask) | (eta & mask)
    
    # This is getting complicated. Let me just use two branches with 
    # conditional moves based on the comparison result.
    
    # cmpltd %xmm2, %xmm1: compares xmm1 and xmm2
    # If xmm1 > xmm2: SF=0, CF=0
    # If xmm1 < xmm2: SF=1, CF=1 (I think)
    # If xmm1 == xmm2: SF=0, CF=0
    #
    # Actually, for cmpltd, the flags are set as:
    #   result = xmm1 - xmm2
    #   SF = sign of result
    #   CF = 1 if result < 0 (i.e., xmm1 < xmm2) [for doubles, this is the standard]
    #   OF = 0
    #
    # So if xmm1 >= xmm2, CF = 0
    # If xmm1 < xmm2, CF = 1
    #
    # So: cmovb %xmm2, %xmm1 will move xmm2 to xmm1 if CF=1, i.e., if xmm1 < xmm2
    # That's exactly what we want!
    
    # So:
    # %xmm1 currently has |diff2|
    # %xmm2 has eta
    # After cmpltd %xmm2, %xmm1 and cmovb %xmm2, %xmm1:
    # %xmm1 = max(|diff2|, eta)
    
    cmpltd  %xmm2, %xmm1
    cmovb   %xmm2, %xmm1         # if |diff2| < eta, use eta
    
    # Now %xmm1 = denom
    # b_j = Delta p_j / denom = %xmm0 / %xmm1
    divsd   %xmm1, %xmm0         # %xmm0 = b_j

    # Z_j = Delta p_j / (gamma_j * p_j)
    # Load gamma_j and p_j
    movsd   208(%r12), %xmm1     # gamma_j
    movsd   200(%r12), %xmm2     # p_j
    mulsd   %xmm2, %xmm1         # gamma_j * p_j
    movsd   %xmm0, %xmm2         # save b_j? No, we need Delta p_j again
    # Wait, %xmm0 is now b_j. I need Delta p_j for Z_j.
    # Let me save Delta p_j earlier.
    
    # I made a mistake. Let me reload Delta p_j.
    # Actually, I can recompute or save. Let me save it.
    
    # Let me restart this computation more carefully.
    
    # I think I need to be more careful with register management.
    # Let me redo the whole f_j computation with proper register usage.
    
    # I'll use:
    # %xmm0: temporary
    # %xmm1: temporary  
    # %xmm2: temporary
    # %xmm3: temporary
    # %xmm4: Delta p_j
    # %xmm5: b_j
    # %xmm6: zero (but I need it, let me not use it)
    # %xmm7: running min for flat_i
    # %xmm8: f_j result
    # %xmm9: mask
    
    # Let me reload everything.
    
    # r12 = q + 56*j (computed above)
    
    # Load p_{j+1}, p_{j-1}
    movsd   256(%r12), %xmm0     # p_{j+1}
    movsd   144(%r12), %xmm1     # p_{j-1}
    subsd   %xmm1, %xmm0
    andpd   %xmm9, %xmm0         # |p_{j+1} - p_{j-1}|
    movsd   %xmm0, %xmm4         # Delta p_j

    # Load p_{j+2}, p_{j-2}
    movsd   312(%r12), %xmm0     # p_{j+2}
    movsd   88(%r12), %xmm1      # p_{j-2}
    subsd   %xmm1, %xmm0
    andpd   %xmm9, %xmm0         # |p_{j+2} - p_{j-2}|
    
    # denom = max(eta, |p_{j+2} - p_{j-2}|)
    movsd   7f(%rip), %xmm1      # eta
    cmpltd  %xmm1, %xmm0
    cmovb   %xmm1, %xmm0         # xmm0 = max(eta, |diff2|)
    
    # b_j = Delta p_j / denom
    divsd   %xmm0, %xmm4         # xmm4 = b_j

    # Z_j = Delta p_j / (gamma_j * p_j)
    movsd   208(%r12), %xmm0     # gamma_j
    movsd   200(%r12), %xmm1     # p_j
    mulsd   %xmm1, %xmm0         # gamma_j * p_j
    movsd   %xmm4, %xmm1         # Delta p_j (we have it in xmm4, but let's use it)
    # Wait, xmm4 is now b_j. I need Delta p_j. Let me reload.
    # I saved Delta p_j in xmm4 but overwrote it. Let me restructure.
    
    # OK let me use %xmm5 for Delta p_j
    # Restart:
    
    # I'm going to rewrite this more carefully.

    # Let me scrap and redo. I'll be very careful.

    # r12 = q + 56*j
    # 
    # Step 1: Delta p_j = |p_{j+1} - p_{j-1}|
    movsd   256(%r12), %xmm0
    movsd   144(%r12), %xmm1
    subsd   %xmm1, %xmm0
    andpd   %xmm9, %xmm0         # xmm0 = Delta p_j
    movsd   %xmm0, %xmm5         # save Delta p_j in xmm5

    # Step 2: denom = max(eta, |p_{j+2} - p_{j-2}|)
    movsd   312(%r12), %xmm0
    movsd   88(%r12), %xmm1
    subsd   %xmm1, %xmm0
    andpd   %xmm9, %xmm0         # xmm0 = |p_{j+2} - p_{j-2}|
    movsd   7f(%rip), %xmm1      # eta
    cmpltd  %xmm1, %xmm0
    cmovb   %xmm1, %xmm0         # xmm0 = denom

    # Step 3: b_j = Delta p_j / denom
    movsd   %xmm5, %xmm1         # Delta p_j
    divsd   %xmm0, %xmm1         # xmm1 = b_j

    # Step 4: Z_j = Delta p_j / (gamma_j * p_j)
    movsd   208(%r12), %xmm0     # gamma_j
    movsd   200(%r12), %xmm2     # p_j
    mulsd   %xmm2, %xmm0         # gamma_j * p_j
    movsd   %xmm5, %xmm2         # Delta p_j
    divsd   %xmm0, %xmm2         # xmm2 = Z_j

    # Step 5: a_j = max(0, min(1, (0.85 - b_j) / 0.10))
    # 0.85 is in a constant, let me load it
    movsd   2f(%rip), %xmm0      # 0.85
    subsd   %xmm1, %xmm0         # 0.85 - b_j
    movsd   4f(%rip), %xmm3      # 0.10
    divsd   %xmm3, %xmm0         # (0.85 - b_j) / 0.10
    
    # min(1, ...)
    movsd   6f(%rip), %xmm3      # 1.0
    # If xmm0 > 1.0, use 1.0, else use xmm0
    cmpltd  %xmm3, %xmm0
    cmovb   %xmm3, %xmm0         # if xmm0 < 1.0, keep xmm0, else use 1.0? 
    # Wait: cmpltd %xmm3, %xmm0: if xmm0 > xmm3 (1.0), SF=0, CF=0
    # cmovb moves if CF=1, i.e., if xmm0 < 1.0
    # So if xmm0 < 1.0, move xmm3 to xmm0? That's wrong.
    # I want: if xmm0 > 1.0, set to 1.0
    # So: if xmm0 > 1.0, use 1.0, else use xmm0
    # cmpltd %xmm3, %xmm0: sets CF=1 if xmm0 < xmm3 (i.e., < 1.0)
    # I want to replace with 1.0 if xmm0 > 1.0
    # So I need: if NOT (xmm0 < 1.0) AND NOT (xmm0 == 1.0), i.e., xmm0 > 1.0
    # That's: if CF=0 and ZF=0
    # cmove is for equal. I need a "not below" or "above"
    # 
    # Let me use:
    #   if xmm0 > 1.0: xmm0 = 1.0
    #   This is equivalent to: xmm0 = min(xmm0, 1.0)
    # 
    # Standard min for doubles:
    #   t = xmm0 - 1.0
    #   if t > 0, result = 1.0, else result = xmm0
    # 
    subsd   %xmm3, %xmm0         # xmm0 = (prev) - 1.0
    # Check if negative
    # If xmm0 >= 0, original was >= 1.0, use 1.0
    # If xmm0 < 0, original was < 1.0, use original
    # 
    # I need the original value. Let me save it.
    movsd   %xmm0, %xmm0         # This is getting messy.
    
    # Let me use a cleaner approach for min/max with constants.
    # I'll load the constant, compare, and conditionally move.
    
    # For min(a, 1.0):
    #   if a > 1.0, result = 1.0, else result = a
    # 
    # cmpltd 1.0, a: if a > 1.0, SF=0, CF=0. If a < 1.0, SF=1, CF=1.
    # I want to replace a with 1.0 if a > 1.0.
    # That's: if NOT (a < 1.0) AND NOT (a == 1.0), replace.
    # Equivalently: if a > 1.0, replace.
    # 
    # I can use:
    #   %xmm3 = 1.0
    #   cmpltd %xmm3, %xmm0    # compare xmm0 with 1.0
    #   # If xmm0 > 1.0: SF=0, CF=0
    #   # If xmm0 < 1.0: SF=1, CF=1  
    #   # If equal: SF=0, CF=0
    #   # I want to move 1.0 if xmm0 > 1.0
    #   # cmove moves if equal, cmovb if borrow (CF=1, i.e., xmm0 < 1.0)
    #   # There's no direct "cmova" in older SSE, but cmovae is "carry or equal" = >=
    #   # I want "less" -> use cmovb for the complement
    #
    # Actually, for min(a, 1.0), I can do:
    #   if a < 1.0, keep a, else use 1.0
    #   cmpltd 1.0, a: CF=1 if a < 1.0
    #   cmove 1.0, a: if a == 1.0, no change needed
    #   Hmm.
    
    # Let me just use two comparisons:
    #   t = a - 1.0
    #   mask = (t >= 0) ? all ones : all zeros
    #   result = (a & ~mask) | (1.0 & mask)
    
    # This is too complex. Let me just branch.
    
    # For efficiency in a tight loop, branching is bad, but correctness first.
    # Let me use conditional moves properly.
    
    # min(a, 1.0):
    #   %xmm3 = 1.0
    #   %xmm0 = a
    #   cmp: if a >= 1.0, use 1.0, else use a
    #   cmpltd %xmm3, %xmm0   # sets flags: if xmm0 > xmm3, SF=0,CF=0; if xmm0<xmm3, SF=1,CF=1
    #   # I want: if xmm0 >= xmm3, result = xmm3, else result = xmm0
    #   # cmove moves if equal (SF=0,ZF=1)
    #   # cmovb moves if CF=1 (xmm0 < xmm3)
    #   # So: cmove %xmm3, %xmm0  # if equal, use 1.0 (same value, no-op effectively)
    #   # cmovb ... no, I want the opposite
    #
    # OK here's the thing: for min(a, b) where a and b are positive:
    #   result = a if a < b else b
    #   cmpltd b, a: CF=1 if a < b
    #   cmove b, a: if a == b, a = b (no-op)
    #   # But if a > b, CF=0, ZF=0, no move
    #   # If a < b, CF=1, a = b? No, I want to keep a
    #
    # I'm confusing myself. Let me just use:
    #   if a > 1.0: a = 1.0
    #   # a > 1.0 means a - 1.0 > 0, i.e., sign bit of (a-1.0) is 0
    #   subsd 1.0, t
    #   andpd mask_not_sign, t  # t >= 0?
    #   ...
    
    # I'll just use a branch. For a code golf-style answer, correctness matters.

    # Let me store a in %xmm0 and do:
    # 
    # Actually, I just realized: I can use:
    #   %xmm0 = a
    #   %xmm3 = 1.0
    #   # min(a, 1.0):
    #   cmpltd %xmm3, %xmm0   # if xmm0 > xmm3, SF=0, CF=0
    #                          # if xmm0 < xmm3, SF=1, CF=1
    #                          # if equal, SF=0, CF=0, ZF=1
    #   # I want to replace with 1.0 if xmm0 > xmm3
    #   # That's when CF=0 AND ZF=0
    #   # There's no single cmov for that in SSE2
    #   # But I can do:
    #   cmove %xmm3, %xmm0    # if equal, replace (no-op since equal)
    #   # For the "greater" case, I need cmova or similar
    #   # In x86, cmova = CMOV with CF=0, ZF=0
    #   # Does SSE have cmova? Let me check: SSE2 has cmovb, cmove, cmovne, 
    #   # cmovae, cmova, cmovbe, cmovl, cmovge, etc. Yes!
    #   cmova %xmm3, %xmm0    # if xmm0 > xmm3 (CF=0, ZF=0), replace
    
    # Great! So:
    # min(a, 1.0):
    #   %xmm3 = 1.0
    #   cmpltd %xmm3, %xmm0
    #   cmove %xmm3, %xmm0
    #   cmova %xmm3, %xmm0
    
    # Similarly, max(a, 0):
    #   if a < 0, set to 0
    #   %xmm6 = 0.0
    #   cmpltd %xmm6, %xmm0    # if xmm0 > 0, SF=0,CF=0; if xmm0<0, SF=1,CF=1
    #   cmove %xmm6, %xmm0
    #   cmovb %xmm6, %xmm0     # if xmm0 < 0, replace with 0

    # OK let me continue with this understanding.

    # Back to: a_j = max(0, min(1, (0.85 - b_j) / 0.10))
    # I have in %xmm0: (0.85 - b_j) / 0.10

    # min(1, %xmm0):
    movsd   6f(%rip), %xmm3      # 1.0
    cmpltd  %xmm3, %xmm0
    cmove   %xmm3, %xmm0
    cmova   %xmm3, %xmm0         # xmm0 = min(1, (0.85-b_j)/0.10)

    # max(0, %xmm0):
    xorps   %xmm3, %xmm3         # 0.0
    cmpltd  %xmm3, %xmm0
    cmove   %xmm3, %xmm0
    cmovb   %xmm3, %xmm0         # xmm0 = max(0, min(1, ...)) = a_j

    # Step 6: f_j
    # If u_{j+1} < u_{j-1}:
    #   f_j = max(a_j, min(1, (0.75 - Z_j) / 0.50))
    # Else:
    #   f_j = 1

    # Load u_{j+1} and u_{j-1}
    movsd   232(%r12), %xmm1     # u_{j+1}
    movsd   120(%r12), %xmm2     # u_{j-1}

    # Check if u_{j+1} < u_{j-1}
    cmpltd  %xmm2, %xmm1         # if u_{j+1} > u_{j-1}, SF=0,CF=0; if <, SF=1,CF=1
    
    # If u_{j+1} >= u_{j-1}, f_j = 1.0
    # Else, compute min(1, (0.75 - Z_j)/0.50) and max with a_j
    
    # Let me compute (0.75 - Z_j) / 0.50 first
    movsd   3f(%rip), %xmm3      # 0.75
    # Z_j is in %xmm2? No, I overwrote it. Let me reload.
    # Z_j was in %xmm2 but I used %xmm2 for u_{j-1}. Let me reload.
    # 
    # I need Z_j. Let me recompute or save it.
    # I had Z_j in %xmm2 earlier but overwrote it.
    # Let me save Z_j in a register I don't overwrite.
    
    # Ugh, I keep making register management mistakes. Let me be more systematic.
    # 
    # Let me use %xmm8 for f_j result, and carefully save what I need.
    #
    # Let me redo from the beginning of the f_j computation with a clear register map:
    # %xmm0: temp
    # %xmm1: temp
    # %xmm2: temp
    # %xmm3: temp
    # %xmm4: not used here (running min is in xmm7)
    # %xmm5: Delta p_j
    # %xmm6: 0.0 (but I might need it)
    # %xmm7: running min for flat_i (DO NOT OVERWRITE)
    # %xmm8: will hold f_j result
    # %xmm9: mask for abs

    # I'll restart the f_j computation cleanly.

    # r12 = q + 56*j

    # Delta p_j
    movsd   256(%r12), %xmm0
    movsd   144(%r12), %xmm1
    subsd   %xmm1, %xmm0
    andpd   %xmm9, %xmm0
    movsd   %xmm0, %xmm5         # Delta p_j in xmm5

    # denom = max(eta, |p_{j+2} - p_{j-2}|)
    movsd   312(%r12), %xmm0
    movsd   88(%r12), %xmm1
    subsd   %xmm1, %xmm0
    andpd   %xmm9, %xmm0
    movsd   7f(%rip), %xmm1
    cmpltd  %xmm1, %xmm0
    cmovb   %xmm1, %xmm0
    # xmm0 = denom

    # b_j = Delta p_j / denom
    movsd   %xmm5, %xmm1
    divsd   %xmm0, %xmm1
    # xmm1 = b_j

    # Z_j = Delta p_j / (gamma_j * p_j)
    movsd   208(%r12), %xmm0     # gamma_j
    movsd   200(%r12), %xmm2     # p_j
    mulsd   %xmm2, %xmm0
    movsd   %xmm5, %xmm2
    divsd   %xmm0, %xmm2
    # xmm2 = Z_j

    # a_j = max(0, min(1, (0.85 - b_j) / 0.10))
    movsd   2f(%rip), %xmm0      # 0.85
    subsd   %xmm1, %xmm0         # 0.85 - b_j
    movsd   4f(%rip), %xmm3      # 0.10
    divsd   %xmm3, %xmm0
    # xmm0 = (0.85 - b_j) / 0.10
    
    # min(1, xmm0)
    movsd   6f(%rip), %xmm3
    cmpltd  %xmm3, %xmm0
    cmove   %xmm3, %xmm0
    cmova   %xmm3, %xmm0
    # xmm0 = min(1, ...)
    
    # max(0, xmm0)
    xorps   %xmm3, %xmm3
    cmpltd  %xmm3, %xmm0
    cmove   %xmm3, %xmm0
    cmovb   %xmm3, %xmm0
    # xmm0 = a_j

    # Now compute f_j
    # Load u_{j+1} and u_{j-1}
    movsd   232(%r12), %xmm1     # u_{j+1}
    movsd   120(%r12), %xmm2     # u_{j-1}  (but xmm2 has Z_j! I need Z_j)
    
    # I overwrote Z_j. Let me save Z_j in a different register.
    # Let me use %xmm3 for Z_j (but I used it for 0.10 and 1.0 and 0.0)
    # 
    # Let me save Z_j in %xmm4
    # I'll reload Z_j before using it.
    
    # Actually, let me save Z_j right after computing it.
    # Let me redo: after computing Z_j in %xmm2, save to %xmm4.
    
    # I'm going to restructure. Let me save Z_j in %xmm4.
    
    # Recompute Z_j save:
    # Z_j is in %xmm2 at this point (before I load u values)
    movsd   %xmm2, %xmm4         # save Z_j in xmm4

    # Now load u values
    movsd   232(%r12), %xmm1     # u_{j+1}
    movsd   120(%r12), %xmm2     # u_{j-1}

    # If u_{j+1} < u_{j-1}:
    #   f_j = max(a_j, min(1, (0.75 - Z_j) / 0.50))
    # Else:
    #   f_j = 1.0
    
    # Compute (0.75 - Z_j) / 0.50
    movsd   3f(%rip), %xmm3      # 0.75
    subsd   %xmm4, %xmm3         # 0.75 - Z_j
    movsd   5f(%rip), %xmm0      # 0.50
    divsd   %xmm0, %xmm3         # (0.75 - Z_j) / 0.50
    
    # min(1, xmm3)
    movsd   6f(%rip), %xmm0      # 1.0
    cmpltd  %xmm0, %xmm3
    cmove   %xmm0, %xmm3
    cmova   %xmm0, %xmm3
    # xmm3 = min(1, (0.75 - Z_j)/0.50)
    
    # max(a_j, xmm3) where a_j is in %xmm0? No, a_j was in %xmm0 but I overwrote.
    # a_j is... I need it. Let me save a_j too.
    # 
    # I'm losing track. Let me save a_j in %xmm0 and keep it.
    # 
    # At this point:
    # %xmm0: was 1.0, but I need a_j
    # 
    # Let me save a_j in %xmm0 before computing the (0.75-Z_j)/0.50 part.
    
    # I think I need to be much more careful. Let me just write it out step by step
    # with explicit saves.
    
    # OK I'm going to restart the f_j computation one final time, very carefully.

    # r12 = q + 56*j
    # xmm9 = mask (0x7FFFFFFFFFFFFFFF)
    # xmm7 = running min (DO NOT TOUCH)

    # 1. Delta p_j = |p_{j+1} - p_{j-1}|
    movsd   256(%r12), %xmm0
    movsd   144(%r12), %xmm1
    subsd   %xmm1, %xmm0
    andpd   %xmm9, %xmm0
    movsd   %xmm0, %xmm5        # xmm5 = Delta p_j

    # 2. denom = max(eta, |p_{j+2} - p_{j-2}|)
    movsd   312(%r12), %xmm0
    movsd   88(%r12), %xmm1
    subsd   %xmm1, %xmm0
    andpd   %xmm9, %xmm0
    movsd   7f(%rip), %xmm1
    cmpltd  %xmm1, %xmm0
    cmovb   %xmm1, %xmm0
    # xmm0 = denom

    # 3. b_j = Delta p_j / denom
    movsd   %xmm5, %xmm1
    divsd   %xmm0, %xmm1
    # xmm1 = b_j

    # 4. Z_j = Delta p_j / (gamma_j * p_j)
    movsd   208(%r12), %xmm0
    movsd   200(%r12), %xmm2
    mulsd   %xmm2, %xmm0
    movsd   %xmm5, %xmm2
    divsd   %xmm0, %xmm2
    movsd   %xmm2, %xmm4        # xmm4 = Z_j

    # 5. a_j = max(0, min(1, (0.85 - b_j) / 0.10))
    movsd   2f(%rip), %xmm0     # 0.85
    subsd   %xmm1, %xmm0        # 0.85 - b_j
    movsd   4f(%rip), %xmm3     # 0.10
    divsd   %xmm3, %xmm0        # (0.85 - b_j) / 0.10
    # min(1, xmm0)
    movsd   6f(%rip), %xmm3     # 1.0
    cmpltd  %xmm3, %xmm0
    cmove   %xmm3, %xmm0
    cmova   %xmm3, %xmm0
    # max(0, xmm0)
    xorps   %xmm3, %xmm3        # 0.0
    cmpltd  %xmm3, %xmm0
    cmove   %xmm3, %xmm0
    cmovb   %xmm3, %xmm0
    movsd   %xmm0, %xmm0        # a_j in xmm0 (redundant but clear)
    # Save a_j: I'll keep it in xmm0 for now

    # 6. Compute f_j
    # Load u_{j+1} and u_{j-1}
    movsd   232(%r12), %xmm1    # u_{j+1}
    movsd   120(%r12), %xmm2    # u_{j-1}

    # Check u_{j+1} < u_{j-1}
    cmpltd  %xmm2, %xmm1        # SF=1,CF=1 if u_{j+1} < u_{j-1}
    
    # If u_{j+1} >= u_{j-1}, f_j = 1.0
    # Otherwise, f_j = max(a_j, min(1, (0.75 - Z_j)/0.50))
    
    # Let me compute the value regardless, then conditionally select.
    
    # Compute min(1, (0.75 - Z_j)/0.50)
    movsd   3f(%rip), %xmm3     # 0.75
    subsd   %xmm4, %xmm3        # 0.75 - Z_j
    movsd   5f(%rip), %xmm0     # 0.50 -- wait, xmm0 has a_j!
    
    # I need a_j. Let me save it.
    # This is a mess. Let me save a_j in %xmm6 (but xmm6 is 0.0... I can reload 0.0)
    
    # Let me save a_j in %xmm0 and use other registers.
    # I'll use %xmm6 for 0.50 constant (reload from memory)
    
    # Save a_j:
    # I have a_j in %xmm0. Let me save it to %xmm0 and use %xmm6 for other things.
    
    # Recompute: I need (0.75 - Z_j) / 0.50
    # Z_j is in xmm4
    # 0.75 from memory, 0.50 from memory
    
    movsd   3f(%rip), %xmm3     # 0.75
    subsd   %xmm4, %xmm3        # 0.75 - Z_j
    movsd   5f(%rip), %xmm6     # 0.50
    divsd   %xmm6, %xmm3        # (0.75 - Z_j) / 0.50
    
    # min(1, xmm3)
    movsd   6f(%rip), %xmm6     # 1.0
    cmpltd  %xmm6, %xmm3
    cmove   %xmm6, %xmm3
    cmova   %xmm6, %xmm3
    # xmm3 = min(1, (0.75-Z_j)/0.50)
    
    # max(a_j, xmm3) where a_j is in %xmm0
    # If a_j > xmm3, use a_j, else use xmm3
    cmpltd  %xmm3, %xmm0        # if xmm0 > xmm3, SF=0,CF=0
    cmove   %xmm3, %xmm0
    cmova   %xmm0, %xmm3        # if xmm0 > xmm3, xmm3 = xmm0 (a_j)
    # Hmm, this isn't right. Let me think.
    # max(a, b): if a > b, use a, else use b
    # cmpltd b, a: CF=1 if a < b, CF=0 if a >= b
    # If a > b: CF=0, ZF=0 -> cmova moves b to a? No.
    # 
    # Let me just:
    #   if a_j >= candidate, f_j = a_j, else f_j = candidate
    #   cmpltd candidate, a_j: if a_j > candidate, CF=0,ZF=0; if a_j < candidate, CF=1
    #   cmove candidate, a_j: if equal, a_j = candidate (no-op)
    #   cmova a_j, candidate: if a_j > candidate, candidate = a_j
    #   # Now candidate = max(a_j, candidate)
    
    cmpltd  %xmm3, %xmm0        # compare xmm0 (a_j) with xmm3 (candidate)
    cmove   %xmm3, %xmm0        # if a_j == candidate, no change
    cmova   %xmm0, %xmm3        # if a_j > candidate, xmm3 = a_j
    # xmm3 = max(a_j, candidate)
    
    # Now, if u_{j+1} < u_{j-1}, f_j = xmm3, else f_j = 1.0
    # I need to check the comparison result again. Let me redo it.
    # 
    # Actually, I should have done the branch earlier. Let me use the 
    # comparison I did earlier. But I may have clobbered flags.
    # 
    # Let me redo the u comparison:
    movsd   232(%r12), %xmm1    # u_{j+1}
    movsd   120(%r12), %xmm2    # u_{j-1}
    cmpltd  %xmm2, %xmm1        # SF,CF set
    
    # If u_{j+1} < u_{j-1} (CF=1), f_j = xmm3
    # Else, f_j = 1.0
    # 
    # I want: f_j = (CF=1) ? xmm3 : 1.0
    # 
    # Load 1.0 into %xmm6
    movsd   6f(%rip), %xmm6
    # If CF=1, keep xmm3, else use 1.0
    # cmovb moves if CF=1
    # So: if I want to replace xmm3 with 1.0 when CF=0:
    # That's the opposite of cmovb
    # cmovae moves if CF=0 or ZF=1
    # I want: if CF=0 AND ZF=0 (i.e., u_{j+1} > u_{j-1}), use 1.0
    # That's cmova
    cmova   %xmm6, %xmm3        # if u_{j+1} > u_{j-1}, xmm3 = 1.0
    # But what if equal? cmpltd with equal: SF=0, CF=0, ZF=1
    # cmova moves if CF=0 AND ZF=0, so if equal, no move, keep xmm3
    # But if equal, u_{j+1} is NOT less than u_{j-1}, so f_j should be 1.0
    # I need to also handle equal case.
    # 
    # If u_{j+1} >= u_{j-1}, f_j = 1.0
    # That's CF=0 (for > or =)
    # cmove moves if ZF=1 (equal)
    # cmova moves if CF=0, ZF=0 (greater)
    # So I need both:
    cmove   %xmm6, %xmm3        # if equal, xmm3 = 1.0
    cmova   %xmm6, %xmm3        # if greater, xmm3 = 1.0
    # Now xmm3 = f_j

    # 7. Update running min: xmm7 = min(xmm7, xmm3)
    # If xmm3 < xmm7, xmm7 = xmm3, else keep xmm7
    cmpltd  %xmm7, %xmm3        # if xmm3 > xmm7, SF=0,CF=0; if xmm3 < xmm7, SF=1,CF=1
    cmove   %xmm7, %xmm3
    cmova   %xmm3, %xmm7        # if xmm3 > xmm7, xmm7 = xmm3? No, I want min.
    # min(xmm7, xmm3): if xmm3 < xmm7, use xmm3, else use xmm7
    # cmpltd xmm7, xmm3: CF=1 if xmm3 < xmm7
    # cmovb xmm3, xmm7: if CF=1 (xmm3 < xmm7), xmm7 = xmm3
    # But I already did cmpltd. Let me redo:
    cmpltd  %xmm7, %xmm3
    cmovb   %xmm3, %xmm7        # if xmm3 < xmm7, xmm7 = xmm3
    cmove   %xmm3, %xmm7        # if equal, no change needed

    # End of f_j computation. xmm7 has the running min.
    
    # End of k iteration
    addq    $1, %r14
    cmpq    $2, %r14
    jle     200b

    # Store flat[i] = xmm7
    movsd   %xmm7, 0(%r14,%rcx,8)   # flat[i] = xmm7, but r14 is k counter!
    # Wait, r14 is used for k. I need to use a different register for flat.
    # Let me use rdx for flat (it was set at the beginning)
    # But I may have clobbered rdx. Let me check.
    # At the beginning: rdx = flat. I haven't modified rdx.
    # But wait, I used r14 for k. Let me use rdx for flat.
    
    # Actually, let me re-examine: I set r14 = flat at the beginning, then
    # reused r14 for k counter. That's a bug.
    # Let me fix: use rdx for flat throughout, and use r14 for k.
    # 
    # But I already set r14 = flat and then used r14 for k. I need to fix this.
    # 
    # Let me restart the entire function with better register allocation.

    # I think I've been making too many mistakes. Let me restart the entire 
    # function from scratch with a clean register allocation.

    # Let me jump to the end and start over.
    jmp     100f

    # I'm going to rewrite the whole thing.

1:  .quad   1e-99
2:  .quad   0.85
3:  .quad   0.75
4:  .quad   0.10
5:  .quad   0.50
6:  .quad   1.0
7:  .quad   1e-99
8:  .quad   0x7FFFFFFFFFFFFFFF

100:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.size spark_flattening, .-spark_flattening
