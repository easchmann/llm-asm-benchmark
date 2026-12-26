# dot: double dot(long n, const double *x, const double *y)
# System V AMD64 ABI
# rdi = n, rsi = x, rdx = y
# returns double in xmm0

.text
.globl dot
.type dot, @function

dot:
    # rdi = n
    # rsi = x
    # rdx = y

    # rcx = n
    mov     rdi, rcx

    # rax = n & -4  (multiple of 4, the vector loop limit)
    mov     rax, rcx
    and     rax, -4

    # vector accumulator
    vpxor   ymm0, ymm0, ymm0

    # pointers for vector loop
    # rsi = x, rdx = y already
    lea     r8, [rsi]          # x base (just use rsi directly)
    # We'll use rsi and rdx as base, and rcx as index*8 offset

    # Vector loop: 4 doubles at a time
    # i from 0 to rax step 4
    # offset = i * 8
    mov     rcx, 0

.Lvec_loop:
    cmp     rcx, rax
    jae     .Lvec_done

    # load x[i..i+3] and y[i..i+3]
    vmovupd ymm1, [rsi + rcx]
    vmulupd ymm1, ymm1, [rdx + rcx]
    vaddpd  ymm0, ymm0, ymm1

    add     rcx, 32             # 4 doubles * 8 bytes
    jmp     .Lvec_loop

.Lvec_done:
    # Reduce ymm0 (4 lanes) to xmm0
    # Add upper 128 bits to lower 128 bits
    vextracthi ymm1, ymm0, 1
    vaddpd   xmm0, xmm0, ymm1    # hmm, need to be careful with types

    # Actually let's do the reduction properly:
    # ymm0 has [s0, s1, s2, s3]
    # We want s0 + s1 + s2 + s3

    # Use vextracthi to get upper 128 bits
    # But we need to work with ymm registers for extracthi
    # Let me redo the reduction more carefully

    # Let's restart the reduction part properly
    # ymm0 = [a, b, c, d] where a is lowest

    # Move ymm0 to a known state
    # vextracthi ymm1, ymm0, 1  -> ymm1 = [0,0,0,0, a, b, c, d] wait no
    # vextracthi extracts the upper 128 bits into a 128-bit register

    # Let me just do it step by step with proper instructions

    # Actually, let me restructure. After the vector loop:
    # ymm0 = [s0, s1, s2, s3]

    # Step 1: Add [s2, s3] to [s0, s1]
    # We can use vpshufd or just add with a shifted version

    # Simpler approach using vextracthi and vpermilpd or similar

    # Let me use a cleaner reduction:
    # Move the lower 128 bits of ymm0 to xmm0 for working
    # But we need all 4 elements

    # Standard 256-bit reduction for 4 doubles:
    # 1. Add upper 128-bit half to lower 128-bit half
    # 2. Add the two 64-bit halves

    # vextracthi ymm1, ymm0, 1 gives ymm1 = [upper128 of ymm0 in low 128, zeros in high 128]
    # Then we add lower 128 of ymm0 to lower 128 of ymm1

    # Let me rewrite from the top of reduction:

    # ymm0 = [s0, s1, s2, s3]
    # ymm1 = [0, 0, 0, 0, s0, s1, s2, s3] after vextracthi ymm1, ymm0, 1? No.
    # vextracthi ymm1, ymm0, 1: ymm1[127:0] = ymm0[255:128], ymm1[255:128] = 0

    # So:
    # vextracthi ymm1, ymm0, 1  =>  ymm1 = [0,0,0,0, s2, s3, ?, ?]
    # Wait, ymm0[255:128] contains s2 and s3 (the upper two doubles)

    # Let me think about the bit layout:
    # ymm0: bits [0:63]=s0, [64:127]=s1, [128:191]=s2, [192:255]=s3
    # ymm0[255:128] = s3, s2 (s3 in bits [255:192], s2 in bits [191:128])
    # vextracthi ymm1, ymm0, 1: ymm1[127:0] = ymm0[255:128], so ymm1[63:0] = s2, ymm1[127:64] = s3
    # ymm1[255:128] = 0

    # Now add lower 128 of ymm0 (s1, s0) to lower 128 of ymm1 (s3, s2):
    # We need to convert to xmm operations or use 256-bit add with zero high part

    # vaddpd xmm0, xmm0, xmm1 doesn't work because we need ymm0's lower part

    # Let me use a different approach:
    # movd xmm0, ymm0  -- no, that's not right either

    # OK let me just do it with explicit steps:

    # Copy ymm0 to a temp, then work with it
    # Actually, the cleanest way:

    # vextracthi ymm1, ymm0, 1   # ymm1 low 128 = ymm0 high 128 = {s2, s3}
    # vaddpd   ymm0, ymm0, ymm1  # ymm0 low 128 = {s0+s2, s1+s3}, high 128 = ymm0_high + 0 = {s2, s3}
    # Now we have in ymm0 low 128: {s0+s2, s1+s3}
    # vpermilpd or vextracthi again to get the sum

    # vextracthi ymm1, ymm0, 1  # now ymm1 low 128 = ymm0 high 128 = {s2, s3}... wait that's stale

    # I'm overcomplicating this. Let me use a well-known pattern:

    # Reduction of 4 doubles in ymm0:
    # 1. vpermilpd ymm1, ymm0, 0b1010  # swap within each 128-bit lane: ymm1 = {s1, s0, s3, s2}
    # 2. vaddpd ymm0, ymm0, ymm1       # ymm0 = {s0+s1, s2+s3, s2+s3, s0+s1}  wait no
    #    Actually: ymm0 = {s0, s1, s2, s3}, ymm1 = {s1, s0, s3, s2}
    #    vaddpd: {s0+s1, s1+s0, s2+s3, s3+s2} = {s0+s1, s0+s1, s2+s3, s2+s3}
    # 3. vextracthi ymm1, ymm0, 1     # ymm1 low 128 = ymm0 high 128 = {s0+s1, s2+s3}
    # 4. vaddpd xmm0, xmm0, xmm1      # but we need the low 128 of ymm0 which is {s2+s3, s2+s3}

    # Hmm, let me just use the simplest correct approach:

    # I'll redo the reduction cleanly in the code below.

    # For now, let me write the scalar loop and fix the reduction.

    # Actually, let me restart with a cleaner implementation.

    # I realize I'm making this too convoluted in comments. Let me just write clean code.

    # Let me scrap and rewrite cleanly.

    # The issue is I need to be more careful. Let me write the final code properly.

    # I'll use this reduction pattern for ymm0 = {d0, d1, d2, d3}:
    #   vpermilpd ymm1, ymm0, 0x39  # ymm1 = {d2, d3, d0, d1}  (0x39 = 0b00111001)
    #   Wait, permilpd index: each 64-bit element i gets index[i].
    #   0x39 = 0011 1001, so element0=idx1, element1=idx3, element2=idx0, element3=idx2
    #   ymm1 = {d1, d3, d0, d2}
    #   vaddpd ymm0, ymm0, ymm1 = {d0+d1, d1+d3, d2+d0, d3+d2}  -- not quite what I want

    # Simplest reliable method:
    #   vextracthi ymm1, ymm0, 1     # ymm1[127:0] = ymm0[255:128] = {d2, d3}
    #   vaddpd   ymm0, ymm0, ymm1   # ymm0[127:0] = {d0+d2, d1+d3}, ymm0[255:128] = {d2+d2, d3+d3} = {2*d2, 2*d3}
    #   Now low 128 of ymm0 has {d0+d2, d1+d3}
    #   We need to add the two doubles in the low 128 bits:
    #   vpermilpd ymm1, ymm0, 0x01  # ymm1[63:0] = ymm0[127:64] = d1+d3, ymm1[127:64] = ymm0[63:0] = d0+d2
    #   Hmm, still not clean.

    # Even simpler: just use two vextracthi/vextractlo or use vpshufd.

    # You know what, the absolute simplest for 4 doubles:
    #   movd   xmm1, [ymm0+16]    -- can't do that with YMM directly in AT&T easily without memory

    # Let me use this well-known idiom:
    #   vpermilpd ymm1, ymm0, 0x39   # 0x39: swap lanes within 128-bit halves
    #                                 # ymm1 = {d2, d3, d0, d1}  -- let me verify
    #                                 # 0x39 = 00111001b
    #                                 # For permilpd, the immediate is 2 bits per 64-bit lane, 4 lanes total = 8 bits
    #                                 # 0x39 = 0b00111001
    #                                 # lane0 (bits 0-7 of imm): 0001 -> index 1
    #                                 # lane1 (bits 8-15): 0011 -> index 3
    #                                 # lane2 (bits 16-23): 0000 -> index 0
    #                                 # lane3 (bits 24-31): 0001 -> index 1
    #                                 # So ymm1 = {d1, d3, d0, d1}  -- that's wrong, lane3 should be d2

    # I'm clearly confusing myself. Let me just use a memory-free but straightforward approach:

    # Reduction using vaddpd with shuffle:
    #   Step 1: Add upper 128 to lower 128
    #   vextracthi ymm1, ymm0, 1
    #   vaddpd   ymm0, ymm0, ymm1    # low 128 of ymm0 = {d0+d2, d1+d3}
    #   Step 2: Add the two 64-bit halves of the low 128
    #   vextracthi ymm1, ymm0, 1    # ymm1[127:0] = ymm0[255:128]... but we care about low 128
    #   # Actually after step 1, ymm0 low 128 = {d0+d2, d1+d3}, ymm0 high 128 = {d2+d2, d3+d3}
    #   # I want (d0+d2) + (d1+d3)
    #   # Use vpermilpd to swap the two doubles in low 128:
    #   vpermilpd ymm1, ymm0, 0x01  # ymm1[63:0] = ymm0[127:64] = d1+d3, ymm1[127:64] = ymm0[63:0] = d0+d2
    #   # Now ymm1 low 128 = {d1+d3, d0+d2}
    #   vaddpd   ymm0, ymm0, ymm1  # low 128 of ymm0 = {d0+d2+d1+d3, d1+d3+d0+d2}
    #   # The answer is in ymm0[63:0]
    #   vzeroupper
    #   movapd   xmm0, xmm0         # or just use xmm0 directly

    # This works! Let me verify once more:
    # After vaddpd ymm0, ymm0, ymm1 where both have low 128 = {A, B} and {B, A}:
    # Result low 128 = {A+B, B+A} = {A+B, A+B}
    # So xmm0 = A+B where A=d0+d2, B=d1+d3. Correct!

    # Great. Now let me also handle: after the vector loop, if rax == 0, ymm0 is still zero,
    # and the reduction gives 0, which is correct.

    # Now the scalar loop for remaining n - rax elements.

    # Let me write the whole thing cleanly now.

    # I've been going in circles in comments. Time to write clean code.

    # Final clean implementation:

    # Reset: this is my final attempt, writing clean code now.

    # rdi = n, rsi = x, rdx = y
    # Save n in rcx
    mov     rcx, rdi

    # Compute vector loop bound
    mov     rax, rcx
    and     rax, -4

    # Clear accumulator
    vpxor   ymm0, ymm0, ymm0

    # Vector loop
    xor     r8, r8            # offset in bytes
    # rax is the count (in elements), so byte limit = rax * 8
    # But I'll compare element count

    # Actually, let me use a count-based loop with r9 as remaining vector count
    mov     r9, rax           # r9 = number of elements in vector part
    shr     r9, 2             # r9 = number of 4-element chunks

.Lvloop:
    test    r9, r9
    jz      .Lvdone

    vmovupd ymm1, [rsi + r8]
    vmulupd ymm1, ymm1, [rdx + r8]
    vaddpd  ymm0, ymm0, ymm1

    add     r8, 32
    dec     r9
    jmp     .Lvloop

.Lvdone:
    # Reduce ymm0 to scalar
    # ymm0 = {d0, d1, d2, d3}
    # Step 1: d0+d2, d1+d3 in low 128
    vextracthi ymm1, ymm0, 1
    vaddpd   ymm0, ymm0, ymm1

    # Step 2: add the two doubles in low 128
    vpermilpd ymm1, ymm0, 0x01
    vaddpd   ymm0, ymm0, ymm1

    # Now xmm0 (low 64 bits of ymm0) has the sum
    # Move to xmm0
    # Actually ymm0[63:0] is the answer. Let's get it into xmm0.
    # The lower 128 bits of ymm0 are in the "xmm0" part when we treat it as xmm.
    # We can just use vextractfi128 or movd.
    # Simpler: the answer is in ymm0's lowest double. Let's move it.
    # Use vextractf128 to get the low 128 bits into xmm0
    vextractf128 xmm0, ymm0, 0

    # Scalar loop for remaining elements
    # Remaining count = rcx - rax
    mov     r9, rcx
    sub     r9, rax

    # r8 points past the vector part, which is correct for scalar part
    # Actually r8 = rax * 8, and x + rax*8 is where scalar part starts. Good.

.Lsloop:
    test    r9, r9
    jz      .Ldone

    vmovsd  xmm1, [rsi + r8]
    vmulpd  xmm1, xmm1, [rdx + r8]
    vaddsd  xmm0, xmm0, xmm1

    add     r8, 8
    dec     r9
    jmp     .Lsloop

.Ldone:
    vzeroupper
    ret

.size dot, .-dot
