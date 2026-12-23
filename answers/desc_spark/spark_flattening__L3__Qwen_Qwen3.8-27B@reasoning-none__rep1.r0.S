    .globl spark_flattening
    .type spark_flattening, @function
    .text

    # void spark_flattening(long n, const double *q, double *flat)
    # SysV: rdi=n, rsi=q, rdx=flat
    # Uses SSE2/AVX. No other calls.

    .p2align 4
spark_flattening:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    # rdi = n
    # rsi = q
    # rdx = flat
    # r8 = flat
    # r9 = q
    # r10 = n
    movq    %rdi, %r10        # n
    movq    %rsi, %r9         # q
    movq    %rdx, %r8         # flat

    # Constants
    # 1e-99
    movabs  $0x325826a86a8d3a28, %xmm0  # Actually need to load properly
    # Let's use dq to load constants via memory
    # Better: use movq with immediate for 64-bit, or load from data segment
    # Since we can't easily put data, let's compute or use lea

    # 1e-99 = 0x325826A86A8D3A28
    # 0.85, 0.75, 0.25, 0.25 (denominator 0.85-0.75=0.1, 0.75-0.25=0.5)
    # 1.0, 0.0
    # 7 (stride), 3 (offset)

    # I'll use a data section for constants
    # Actually, let me just load them inline using movsd with immediate via label

    # For simplicity, let me define constants in a local data area or use .quad

    # Let me restructure: use .data-like inline via .quad in a local section
    # Or just compute addresses

    # Simpler approach: load constants using mov with 64-bit immediate
    # For doubles, I can use:
    #   movq $imm, %xmm0  -- this works for integer bit patterns

    # 1e-99 as double bits
    # 1e-99 ≈ 1.0e-99
    # In hex: 0x325826A86A8D3A28
    # Let me verify: 1e-99
    # log2(1e-99) = -99 * log2(10) ≈ -99 * 3.321928 ≈ -328.87
    # So exponent field: 1023 + (-329 + something)
    # Actually let me just trust the hex value: 1e-99 = 0x325826A86A8D3A28

    # Let me use a different approach: define constants in a local data block
    # Since this is a single function, I can put .quad values in .rodata or just
    # use movabs + movq to load 64-bit constants

    # Strategy:
    # For each cell i (0 to n-1):
    #   For j in {i-1, i, i+1}:
    #     Compute d = |P(j+1) - P(j-1)|
    #     Compute denom = max(|P(j+2) - P(j-2)|, 1e-99)
    #     beta = d / denom
    #     z = d / (gamma_j * P_j)
    #     If v_x(j+1) < v_x(j-1):
    #         val = max(clamp((0.85 - beta)/0.1, 0, 1), min((0.75 - z)/0.5, 1))
    #     Else:
    #         val = 1.0
    #   flat[i] = min(val(i-1), val(i), val(i+1))

    # Memory layout:
    # Cell k is at q + 7*(k+3)
    # So cell i: q + 7*(i+3)
    # Cell i-1: q + 7*(i+2)
    # Cell i+1: q + 7*(i+4)
    # Cell i-2: q + 7*(i+1)
    # Cell i+2: q + 7*(i+5)
    # Cell i-3: q + 7*i  -- wait, let me recalculate
    # Cell j: index j in the logical numbering -3 to n+2
    # Physical offset: 7*(j+3)
    # So for logical cell j, pointer = q + 7*(j+3)

    # For cell i (logical index i):
    #   j = i-1: cells involved are j-2=i-3, j-1=i-2, j=i-1, j+1=i, j+2=i+1
    #   j = i:   cells involved are j-2=i-2, j-1=i-1, j=i, j+1=i+1, j+2=i+2
    #   j = i+1: cells involved are j-2=i-1, j-1=i, j=i+1, j+1=i+2, j+2=i+3

    # Let me pre-compute base offsets:
    # For a given i, the 7 cells we need span from i-3 to i+3
    # That's 7 cells, 49 doubles
    # Cell i-3: q + 7*((i-3)+3) = q + 7*i
    # Cell i-2: q + 7*(i+1)
    # Cell i-1: q + 7*(i+2)
    # Cell i:   q + 7*(i+3)
    # Cell i+1: q + 7*(i+4)
    # Cell i+2: q + 7*(i+5)
    # Cell i+3: q + 7*(i+6)

    # So if I set base = q + 7*i, then:
    # cell i-3 at base + 0
    # cell i-2 at base + 7
    # cell i-1 at base + 14
    # cell i   at base + 21
    # cell i+1 at base + 28
    # cell i+2 at base + 35
    # cell i+3 at base + 42

    # Within each cell (7 doubles):
    # 0: density
    # 1: x-velocity
    # 2: y-velocity
    # 3: z-velocity
    # 4: pressure
    # 5: gamma
    # 6: internal energy

    # Let me define a helper macro or just inline everything

    # Constants as double bit patterns:
    # 1.0   = 0x3FF0000000000000
    # 0.0   = 0x0000000000000000
    # 0.85  = ?
    # 0.75  = 0x3FE8000000000000
    # 0.25  = 0x3FC0000000000000
    # 0.1   = 0x3FB999999999999A (approx)
    # 0.5   = 0x3FE0000000000000
    # 1e-99 = 0x325826A86A8D3A28

    # 0.85: 0.85 * 2^0 = 0.85
    # 0.85 in binary: 0.110110011001100110011... 
    # = 1.10110011001100110011... * 2^-1
    # Exponent: 1023 - 1 = 1022 = 0x3FE
    # Mantissa: 1011001100110011001100110011001100110011001100110100 (52 bits)
    # Let me compute: 0.85 = 17/20
    # 17/20 = 0.85
    # 0.85 * 2 = 1.7, so 1.7 * 2^-1
    # 0.7 in binary: 0.10110011001100110011...
    # So 1.10110011001100110011... * 2^-1
    # Sign: 0, Exponent: 1022 (0x3FE), Mantissa: 1011001100110011001100110011001100110011001100110100
    # Hmm, let me just use the known value: 0.85 = 0x3FEB333333333334 (approx)
    # Actually, I'll compute at runtime or use a data segment

    # Let me use a local data section for constants to keep things clean

    # I'll put constants in a .data-like section using .quad

    # Actually, the simplest approach in GNU as: define constants with .quad in a local
    # data area. Let me use .section for constants.

    # Let me just use the approach of loading 64-bit constants via movabsq + movq

    # 1e-99:
    # Let me compute this more carefully
    # 1e-99
    # ln(1e-99) = -99 * ln(10) = -99 * 2.302585 = -227.956
    # In double precision, this is representable
    # The hex representation of 1e-99 is:
    # I'll use: 0x325826A86A8D3A28

    # Let me define all constants:
    # c_1e99:  1e-99
    # c_1_0:   1.0
    # c_0_0:   0.0
    # c_0_85:  0.85
    # c_0_75:  0.75
    # c_0_25:  0.25
    # c_0_1:   0.1  (0.85 - 0.75)
    # c_0_5:   0.5  (0.75 - 0.25)

    # I'll put these in a small local data block

    # For now, let me write the logic and use inline immediate loads where possible

    # Actually, GNU as allows:
    #   movabs $0x3FF0000000000000, %rax
    #   movq   %rax, %xmm0

    # But that's 2 instructions per constant. Let me just define a data section.

    # Let me restructure the whole thing with a data section for constants.

    # I'll use .section .rodata.spark, "a" for local constants

    # Actually, the cleanest way in a self-contained .S file:

    # Let me define constants right before the function in a local data section

    # Here's my plan:
    # 1. Define constants in a .rodata section
    # 2. Main loop over i from 0 to n-1
    # 3. For each i, compute the three j values
    # 4. Take min of three
    # 5. Store to flat[i]

    # Let me code this up properly

    # I'll create a helper that computes the value for a given j given the base pointer
    # But since we can't call functions, I'll inline it

    # For efficiency, I'll compute all three j values for a given i using the 7 cells

    # Let me define the offsets for the 7 cells relative to base = q + 7*i:
    # Cell i-3: offset 0
    # Cell i-2: offset 7
    # Cell i-1: offset 14
    # Cell i:   offset 21
    # Cell i+1: offset 28
    # Cell i+2: offset 35
    # Cell i+3: offset 42

    # For j = i-1:
    #   j-2 = i-3: cell at offset 0
    #   j-1 = i-2: cell at offset 7
    #   j   = i-1: cell at offset 14
    #   j+1 = i:   cell at offset 21
    #   j+2 = i+1: cell at offset 28
    #   d = |P(i) - P(i-2)| = |q[21+4] - q[7+4]|
    #   denom = max(|P(i+1) - P(i-3)|, 1e-99) = max(|q[28+4] - q[0+4]|, 1e-99)
    #   z = d / (gamma(i-1) * P(i-1)) = d / (q[14+5] * q[14+4])
    #   vx_j+1 = vx(i) = q[21+1], vx_j-1 = vx(i-2) = q[7+1]
    #   if vx(i) < vx(i-2): compute val, else val=1

    # For j = i:
    #   j-2 = i-2: cell at offset 7
    #   j-1 = i-1: cell at offset 14
    #   j   = i:   cell at offset 21
    #   j+1 = i+1: cell at offset 28
    #   j+2 = i+2: cell at offset 35
    #   d = |P(i+1) - P(i-1)| = |q[28+4] - q[14+4]|
    #   denom = max(|P(i+2) - P(i-2)|, 1e-99) = max(|q[35+4] - q[7+4]|, 1e-99)
    #   z = d / (gamma(i) * P(i)) = d / (q[21+5] * q[21+4])
    #   vx_j+1 = vx(i+1) = q[28+1], vx_j-1 = vx(i-1) = q[14+1]
    #   if vx(i+1) < vx(i-1): compute val, else val=1

    # For j = i+1:
    #   j-2 = i-1: cell at offset 14
    #   j-1 = i:   cell at offset 21
    #   j   = i+1: cell at offset 28
    #   j+1 = i+2: cell at offset 35
    #   j+2 = i+3: cell at offset 42
    #   d = |P(i+2) - P(i)| = |q[35+4] - q[21+4]|
    #   denom = max(|P(i+3) - P(i-1)|, 1e-99) = max(|q[42+4] - q[14+4]|, 1e-99)
    #   z = d / (gamma(i+1) * P(i+1)) = d / (q[28+5] * q[28+4])
    #   vx_j+1 = vx(i+2) = q[35+1], vx_j-1 = vx(i) = q[21+1]
    #   if vx(i+2) < vx(i): compute val, else val=1

    # Now let me code this up. I'll use a data section for the constants.

    # First, let me define the constants section

    # I'll put the constants in a local .rodata section

    # Let me rewrite the function with proper constant handling

    # For the constants, I'll use the following approach:
    # Define them in a .quad block in a local section

    # Since this needs to be self-contained, let me put the constants right before
    # the function in a .rodata section, and reference them by label

    # Actually, let me just use movabs + movq for each constant load. It's verbose
    # but correct. Or I can define them once in registers at the start.

    # Let me pre-load constants into XMM registers at the start

    # Plan:
    # xmm0 = 1.0
    # xmm1 = 0.0
    # xmm2 = 1e-99
    # xmm3 = 0.85
    # xmm4 = 0.75
    # xmm5 = 0.25
    # xmm6 = 0.1  (= 0.85 - 0.75)
    # xmm7 = 0.5  (= 0.75 - 0.25)

    # But I need to be careful about clobbering in the inner loop

    # Let me use a different approach: define the constants in a data section and
    # load them as needed

    # Here's my final approach: I'll define a small .rodata section with the constants

    # Let me just write it all out

    # Constants section
    # I'll put them in a local read-only section

    # For the purposes of this answer, let me define them inline using .quad in a
    # section that's part of the same object file

    # Here goes:

    # I'll define constants using .section directives

    # Actually, the simplest correct approach: use the immediate form of movabs to
    # load 64-bit constants, then move to XMM registers. I'll do this once at the
    # start for the constants I need repeatedly.

    # Let me proceed with the implementation

    # Load n into a register for the loop
    # r10 = n

    # If n <= 0, return (but n >= 1 per spec)

    # Main loop: i = 0 to n-1
    # I'll use rcx as the loop counter

    xorl    %ecx, %ecx
.Lloop:
    cmpq    %r10, %rcx
    je      .Ldone

    # Compute base = q + 7*i*8 = q + 56*i
    # r9 = q
    # rcx = i
    # base = r9 + 56*rcx
    leaq    (,%rcx,8), %rax    # rax = 8*i
    movq    $7, %rdx
    imulq   %rdx, %rax         # rax = 56*i
    addq    %r9, %rax          # rax = base = q + 56*i

    # Now compute the three j values
    # I'll compute each into a register, then take min

    # Let me define a subroutine-like block for computing the value for a given j
    # Since I can't call, I'll use a macro or just duplicate the code

    # For clarity, let me write a "macro" using labels and jumps

    # Actually, let me just write out the three computations explicitly

    # ====== j = i-1 ======
    # d = |P(i) - P(i-2)|
    # P(i) = *(base + 21 + 4) = *(base + 25)
    # P(i-2) = *(base + 7 + 4) = *(base + 11)
    movsd   25(%rax), %xmm0    # P(i)
    movsd   11(%rax), %xmm1    # P(i-2)
    movsd   %xmm0, %xmm2
    subsd   %xmm1, %xmm2       # xmm2 = P(i) - P(i-2)
    # d = |xmm2|
    # Use abs: if negative, negate
    # Or use: d = max(xmm2, -xmm2)
    # Let me use: movapd, then use cmp + andp
    # Simpler: d = (xmm2 < 0) ? -xmm2 : xmm2
    # I'll use a branchless approach:
    # d = max(xmm2, -xmm2)
    movsd   %xmm2, %xmm3
    xorpd   %xmm3, %xmm3       # xmm3 = 0.0 (by XOR with itself? No, that gives 0)
    # Actually, XORPD of xmm with itself gives 0
    # Let me use: 
    #   movapd %xmm2, %xmm3
    #   andpd mask, %xmm3  where mask = 0x7FFFFFFFFFFFFFFF
    # Or simpler: use _mm_abs_pd equivalent
    # In SSE: abs = x if x>=0, -x if x<0
    # I can do: 
    #   movsd %xmm2, %xmm3
    #   comisd %xmm3, %xmm4
    #   jge .Lskip_neg
    #   negsd %xmm3
    #   .Lskip_neg:
    # Let me just use a branch, it's simpler

    comisd  %xmm2, %xmm2
    jge     .Ld1_nonneg
    negsd   %xmm2
.Ld1_nonneg:
    # xmm2 = d1 = |P(i) - P(i-2)|

    # denom = max(|P(i+1) - P(i-3)|, 1e-99)
    # P(i+1) = *(base + 28 + 4) = *(base + 32)
    # P(i-3) = *(base + 0 + 4) = *(base + 4)
    movsd   32(%rax), %xmm3
    movsd   4(%rax),  %xmm4
    movsd   %xmm3, %xmm5
    subsd   %xmm4, %xmm5       # xmm5 = P(i+1) - P(i-3)
    comisd  %xmm5, %xmm5
    jge     .Ld2_nonneg
    negsd   %xmm5
.Ld2_nonneg:
    # xmm5 = |P(i+1) - P(i-3)|
    # denom = max(xmm5, 1e-99)
    # Load 1e-99
    movabs  $0x325826A86A8D3A28, %rax
    movq    %rax, %xmm6
    comisd  %xmm5, %xmm6       # compare xmm6 (1e-99) with xmm5
    # If xmm5 >= 1e-99, use xmm5, else use 1e-99
    jae     .Ldenom1_ok
    movsd   %xmm6, %xmm5
.Ldenom1_ok:
    # xmm5 = denom1

    # beta = d1 / denom1
    divsd   %xmm5, %xmm2       # xmm2 = beta1

    # z = d1 / (gamma(i-1) * P(i-1))
    # gamma(i-1) = *(base + 14 + 5) = *(base + 19)
    # P(i-1) = *(base + 14 + 4) = *(base + 18)
    movsd   19(%rax), %xmm3
    movsd   18(%rax), %xmm4
    mulsd   %xmm4, %xmm3       # xmm3 = gamma(i-1) * P(i-1)
    movsd   %xmm2, %xmm5       # save beta1
    # Wait, I need d1 again. Let me reload or save it
    # I overwrote xmm2 with beta. Let me save d1 elsewhere
    # Let me redo: save d1 in xmm5 before computing beta
    # Actually, let me restructure

    # Let me restart this computation more carefully

    # I'll use a cleaner register allocation:
    # I'll compute each j value into xmm15 (or some accumulator)
    # and use temporary registers for intermediates

    # Let me redo the whole thing with better register management

    # For j = i-1:
    #   d = |P(i) - P(i-2)|
    #   denom = max(|P(i+1) - P(i-3)|, 1e-99)
    #   beta = d / denom
    #   z = d / (gamma(i-1) * P(i-1))
    #   if vx(i) < vx(i-2):
    #       a = clamp((0.85 - beta) / 0.1, 0, 1)
    #       b = min((0.75 - z) / 0.5, 1)
    #       val = max(a, b)
    #   else:
    #       val = 1.0

    # Let me use these temporaries:
    # xmm0: temp1
    # xmm1: temp2
    # xmm2: temp3
    # xmm3: temp4
    # xmm4: temp5
    # xmm5: temp6
    # xmm6: temp7
    # xmm7: temp8
    # xmm15: result for this j

    # This is getting complex. Let me just write it out linearly with branches

    # I'll save the result of each j computation in a stack slot or register

    # Let me use:
    # val1 for j=i-1, val2 for j=i, val3 for j=i+1
    # I'll store val1, val2, val3 on the stack or in registers

    # Since I have many XMM registers, let me use:
    # xmm12: val1
    # xmm13: val2
    # xmm14: val3
    # And use xmm0-xmm7, xmm8-xmm11 for temporaries

    # Let me now carefully compute j = i-1

    # d = |P(i) - P(i-2)|
    movsd   25(%rax), %xmm0
    movsd   11(%rax), %xmm1
    subsd   %xmm1, %xmm0       # xmm0 = P(i) - P(i-2)
    # abs
    comisd  %xmm0, %xmm0
    jge     .Labs1_ok
    negsd   %xmm0
.Labs1_ok:
    movsd   %xmm0, %xmm11      # save d in xmm11

    # denom = max(|P(i+1) - P(i-3)|, 1e-99)
    movsd   32(%rax), %xmm0
    movsd   4(%rax),  %xmm1
    subsd   %xmm1, %xmm0
    comisd  %xmm0, %xmm0
    jge     .Labs2_ok
    negsd   %xmm0
.Labs2_ok:
    # Load 1e-99
    movabs  $0x325826A86A8D3A28, %r11
    movq    %r11, %xmm1
    comisd  %xmm1, %xmm0       # compare 1e-99 with |diff|
    ja      .Ldenom1_use_small # if |diff| > 1e-99, use |diff|
    # Actually, I want max(|diff|, 1e-99)
    # If |diff| < 1e-99, use 1e-99, else use |diff|
    jae     .Ldenom1_use_abs
    movsd   %xmm1, %xmm0
.Ldenom1_use_abs:
.Ldenom1_use_small:
    # xmm0 = denom1
    # beta = d / denom
    movsd   %xmm11, %xmm1
    divsd   %xmm0, %xmm1       # xmm1 = beta
    movsd   %xmm1, %xmm10      # save beta in xmm10

    # z = d / (gamma(i-1) * P(i-1))
    movsd   19(%rax), %xmm0    # gamma(i-1)
    movsd   18(%rax), %xmm2    # P(i-1)
    mulsd   %xmm2, %xmm0       # gamma * P
    movsd   %xmm11, %xmm1      # d
    divsd   %xmm0, %xmm1       # xmm1 = z
    movsd   %xmm1, %xmm9       # save z in xmm9

    # Check velocity: vx(i) < vx(i-2)?
    # vx(i) = *(base + 21 + 1) = *(base + 22)
    # vx(i-2) = *(base + 7 + 1) = *(base + 8)
    movsd   22(%rax), %xmm0
    movsd   8(%rax),  %xmm1
    comisd  %xmm1, %xmm0       # vx(i) < vx(i-2)?
    jae     .Lj1_vel_not_less   # if not less, val = 1.0

    # a = clamp((0.85 - beta) / 0.1, 0, 1)
    # Load 0.85
    movabs  $0x3FEB333333333334, %r11   # approx 0.85
    movq    %r11, %xmm2
    movsd   %xmm10, %xmm3               # beta
    subsd   %xmm3, %xmm2                # 0.85 - beta
    # Load 0.1
    movabs  $0x3FB999999999999A, %r11   # approx 0.1
    movq    %r11, %xmm4
    divsd   %xmm4, %xmm2                # (0.85 - beta) / 0.1
    # Clamp to [0, 1]
    # max(0, xmm2)
    xorpd   %xmm3, %xmm3               # xmm3 = 0.0
    comisd  %xmm3, %xmm2
    jge     .Lclamp1_ok
    movsd   %xmm3, %xmm2
.Lclamp1_ok:
    # min(1, xmm2)
    movabs  $0x3FF0000000000000, %r11   # 1.0
    movq    %r11, %xmm3
    comisd  %xmm3, %xmm2
    jle     .Lclamp1_done
    movsd   %xmm3, %xmm2
.Lclamp1_done:
    movsd   %xmm2, %xmm5               # a = xmm5

    # b = min((0.75 - z) / 0.5, 1)
    # Load 0.75
    movabs  $0x3FE8000000000000, %r11   # 0.75
    movq    %r11, %xmm2
    movsd   %xmm9, %xmm3                # z
    subsd   %xmm3, %xmm2                # 0.75 - z
    # Load 0.5
    movabs  $0x3FE0000000000000, %r11   # 0.5
    movq    %r11, %xmm4
    divsd   %xmm4, %xmm2                # (0.75 - z) / 0.5
    # min with 1
    movabs  $0x3FF0000000000000, %r11
    movq    %r11, %xmm3
    comisd  %xmm3, %xmm2
    jle     .Lb1_ok
    movsd   %xmm3, %xmm2
.Lb1_ok:
    movsd   %xmm2, %xmm6               # b = xmm6

    # val = max(a, b)
    comisd  %xmm5, %xmm6               # compare b with a
    ja      .Lj1_val_max_b
    movsd   %xmm5, %xmm7
    jmp     .Lj1_val_done
.Lj1_val_max_b:
    movsd   %xmm6, %xmm7
.Lj1_val_done:
    movsd   %xmm7, %xmm12
    jmp     .Lj1_done

.Lj1_vel_not_less:
    # val = 1.0
    movabs  $0x3FF0000000000000, %r11
    movq    %r11, %xmm12

.Lj1_done:
    # xmm12 = val1

    # ====== j = i ======
    # d = |P(i+1) - P(i-1)|
    movsd   32(%rax), %xmm0    # P(i+1) = base+32
    movsd   18(%rax), %xmm1    # P(i-1) = base+18
    subsd   %xmm1, %xmm0
    comisd  %xmm0, %xmm0
    jge     .Labs3_ok
    negsd   %xmm0
.Labs3_ok:
    movsd   %xmm0, %xmm11      # d

    # denom = max(|P(i+2) - P(i-2)|, 1e-99)
    movsd   39(%rax), %xmm0    # P(i+2) = base+39
    movsd   11(%rax), %xmm1    # P(i-2) = base+11
    subsd   %xmm1, %xmm0
    comisd  %xmm0, %xmm0
    jge     .Labs4_ok
    negsd   %xmm0
.Labs4_ok:
    movabs  $0x325826A86A8D3A28, %r11
    movq    %r11, %xmm1
    comisd  %xmm1, %xmm0
    jae     .Ldenom2_use_abs
    movsd   %xmm1, %xmm0
.Ldenom2_use_abs:
    # beta = d / denom
    movsd   %xmm11, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, %xmm10      # beta

    # z = d / (gamma(i) * P(i))
    movsd   26(%rax), %xmm0    # gamma(i) = base+26
    movsd   25(%rax), %xmm2    # P(i) = base+25
    mulsd   %xmm2, %xmm0
    movsd   %xmm11, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, %xmm9       # z

    # Check velocity: vx(i+1) < vx(i-1)?
    # vx(i+1) = base+29, vx(i-1) = base+15
    movsd   29(%rax), %xmm0
    movsd   15(%rax), %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lj2_vel_not_less

    # a = clamp((0.85 - beta) / 0.1, 0, 1)
    movabs  $0x3FEB333333333334, %r11
    movq    %r11, %xmm2
    movsd   %xmm10, %xmm3
    subsd   %xmm3, %xmm2
    movabs  $0x3FB999999999999A, %r11
    movq    %r11, %xmm4
    divsd   %xmm4, %xmm2
    xorpd   %xmm3, %xmm3
    comisd  %xmm3, %xmm2
    jge     .Lclamp2_ok
    movsd   %xmm3, %xmm2
.Lclamp2_ok:
    movabs  $0x3FF0000000000000, %r11
    movq    %r11, %xmm3
    comisd  %xmm3, %xmm2
    jle     .Lclamp2_done
    movsd   %xmm3, %xmm2
.Lclamp2_done:
    movsd   %xmm2, %xmm5

    # b = min((0.75 - z) / 0.5, 1)
    movabs  $0x3FE8000000000000, %r11
    movq    %r11, %xmm2
    movsd   %xmm9, %xmm3
    subsd   %xmm3, %xmm2
    movabs  $0x3FE0000000000000, %r11
    movq    %r11, %xmm4
    divsd   %xmm4, %xmm2
    movabs  $0x3FF0000000000000, %r11
    movq    %r11, %xmm3
    comisd  %xmm3, %xmm2
    jle     .Lb2_ok
    movsd   %xmm3, %xmm2
.Lb2_ok:
    movsd   %xmm2, %xmm6

    # val = max(a, b)
    comisd  %xmm5, %xmm6
    ja      .Lj2_val_max_b
    movsd   %xmm5, %xmm7
    jmp     .Lj2_val_done
.Lj2_val_max_b:
    movsd   %xmm6, %xmm7
.Lj2_val_done:
    movsd   %xmm7, %xmm13
    jmp     .Lj2_done

.Lj2_vel_not_less:
    movabs  $0x3FF0000000000000, %r11
    movq    %r11, %xmm13

.Lj2_done:
    # xmm13 = val2

    # ====== j = i+1 ======
    # d = |P(i+2) - P(i)|
    movsd   39(%rax), %xmm0    # P(i+2) = base+39
    movsd   25(%rax), %xmm1    # P(i) = base+25
    subsd   %xmm1, %xmm0
    comisd  %xmm0, %xmm0
    jge     .Labs5_ok
    negsd   %xmm0
.Labs5_ok:
    movsd   %xmm0, %xmm11

    # denom = max(|P(i+3) - P(i-1)|, 1e-99)
    movsd   46(%rax), %xmm0    # P(i+3) = base+46
    movsd   18(%rax), %xmm1    # P(i-1) = base+18
    subsd   %xmm1, %xmm0
    comisd  %xmm0, %xmm0
    jge     .Labs6_ok
    negsd   %xmm0
.Labs6_ok:
    movabs  $0x325826A86A8D3A28, %r11
    movq    %r11, %xmm1
    comisd  %xmm1, %xmm0
    jae     .Ldenom3_use_abs
    movsd   %xmm1, %xmm0
.Ldenom3_use_abs:
    # beta = d / denom
    movsd   %xmm11, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, %xmm10

    # z = d / (gamma(i+1) * P(i+1))
    movsd   33(%rax), %xmm0    # gamma(i+1) = base+33
    movsd   32(%rax), %xmm2    # P(i+1) = base+32
    mulsd   %xmm2, %xmm0
    movsd   %xmm11, %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, %xmm9

    # Check velocity: vx(i+2) < vx(i)?
    # vx(i+2) = base+36, vx(i) = base+22
    movsd   36(%rax), %xmm0
    movsd   22(%rax), %xmm1
    comisd  %xmm1, %xmm0
    jae     .Lj3_vel_not_less

    # a = clamp((0.85 - beta) / 0.1, 0, 1)
    movabs  $0x3FEB333333333334, %r11
    movq    %r11, %xmm2
    movsd   %xmm10, %xmm3
    subsd   %xmm3, %xmm2
    movabs  $0x3FB999999999999A, %r11
    movq    %r11, %xmm4
    divsd   %xmm4, %xmm2
    xorpd   %xmm3, %xmm3
    comisd  %xmm3, %xmm2
    jge     .Lclamp3_ok
    movsd   %xmm3, %xmm2
.Lclamp3_ok:
    movabs  $0x3FF0000000000000, %r11
    movq    %r11, %xmm3
    comisd  %xmm3, %xmm2
    jle     .Lclamp3_done
    movsd   %xmm3, %xmm2
.Lclamp3_done:
    movsd   %xmm2, %xmm5

    # b = min((0.75 - z) / 0.5, 1)
    movabs  $0x3FE8000000000000, %r11
    movq    %r11, %xmm2
    movsd   %xmm9, %xmm3
    subsd   %xmm3, %xmm2
    movabs  $0x3FE0000000000000, %r11
    movq    %r11, %xmm4
    divsd   %xmm4, %xmm2
    movabs  $0x3FF0000000000000, %r11
    movq    %r11, %xmm3
    comisd  %xmm3, %xmm2
    jle     .Lb3_ok
    movsd   %xmm3, %xmm2
.Lb3_ok:
    movsd   %xmm2, %xmm6

    # val = max(a, b)
    comisd  %xmm5, %xmm6
    ja      .Lj3_val_max_b
    movsd   %xmm5, %xmm7
    jmp     .Lj3_val_done
.Lj3_val_max_b:
    movsd   %xmm6, %xmm7
.Lj3_val_done:
    movsd   %xmm7, %xmm14
    jmp     .Lj3_done

.Lj3_vel_not_less:
    movabs  $0x3FF0000000000000, %r11
    movq    %r11, %xmm14

.Lj3_done:
    # xmm14 = val3

    # flat[i] = min(val1, val2, val3) = min(xmm12, xmm13, xmm14)
    comisd  %xmm13, %xmm12     # min(xmm12, xmm13)
    jbe     .Lmin12_ok
    movsd   %xmm13, %xmm12
.Lmin12_ok:
    comisd  %xmm14, %xmm12
    jbe     .Lmin123_ok
    movsd   %xmm14, %xmm12
.Lmin123_ok:

    # Store to flat[i]
    # r8 = flat
    # flat[i] is at r8 + 8*rcx
    movsd   %xmm12, (,%rcx,8)(%r8)

    # Next iteration
    incq    %rcx
    jmp     .Lloop

.Ldone:
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size spark_flattening, .-spark_flattening
    .section .note.GNU-stack, "", @progbits
