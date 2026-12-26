.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # Prologue: save callee-saved registers we use (r12)
    pushq   %r12

    # Save arguments in registers we will keep
    movq    %rdi, %r10          # r10 = n
    movq    %rsi, %rsi          # rsi = A (base)
    movq    %rdx, %rdx          # rdx = B (base)
    movq    %r8,  %r8           # r8  = x (base)
    movq    %r9,  %r9           # r9  = y (base, will become current output pointer)

    # xmm0 = alpha, xmm1 = beta  (already in place)

    # Compute row stride in bytes = n * 8
    leaq    (%r10,%r10,4), %r11  # r11 = n*5
    shlq    $1, %r11              # r11 = n*10? Wait, better: n*8 = n<<3
    # Let's do it cleanly:
    movq    %r10, %r11
    shlq    $3, %r11              # r11 = n * 8 (row stride in bytes)

    # Number of full 4-element vectors per row
    movq    %r10, %r12
    shrq    $2, %r12              # r12 = n / 4 (floor)

    # Outer loop index i in rax
    xorq    %rax, %rax

.outer_loop:
    # Zero vector accumulators for A*x and B*x
    vxorpd  %ymm2, %ymm2, %ymm2   # ymm2 = 0
    vxorpd  %ymm3, %ymm3, %ymm3   # ymm3 = 0
    # Zero scalar remainder accumulators (low 64 bits of xmm7, xmm8)
    vxorpd  %xmm7, %xmm7, %xmm7
    vxorpd  %xmm8, %xmm8, %xmm8

    # Inner loop index rcx = 0
    xorq    %rcx, %rcx

    # Vector inner loop: process 4 doubles per iteration
    testq   %r12, %r12
    jz      .scalar_loop          # if n < 4, skip vector loop

.vector_loop:
    # Load 4 doubles from A row, B row, and x
    vmovupd (%rsi,%rcx,8), %ymm5  # A[i*n + rcx*4 ... rcx*4+3]  (scale 8 because index is in 4-double chunks? Wait)
    # Actually rcx counts vectors (each 4 doubles). Byte offset = rcx * 32.
    # But using (%rsi,%rcx,8) would be rcx*8 bytes. We need rcx*32.
    # Let's fix: use (%rsi,%rcx,8) with rcx in units of 4 doubles? No, better to keep rcx as element index? 
    # In plan: rcx increments by 1 each vector iteration, and we use rcx*32 for byte offset.
    # So we need addressing with scale 32. But x86 doesn't have scale 32. We can do:
    #   leaq (%rsi,%rcx,8), %reg  then use (%reg,%rcx,8)? No.
    # Simpler: keep rcx as byte offset? Or use a separate register for byte offset.
    # Let's restructure: use rcx as element index (0..n-1) but vector loop steps by 4.
    # But the plan says rcx is inner loop index, incremented by 1 per vector (4 elements).
    # So byte offset = rcx * 32. We can compute as rcx*32 = (rcx<<5). Use lea or shift.
    # Since we have to do it every iteration, better to keep a byte offset register.
    # Let's change: use rbx as byte offset for vector loop, initialized to 0, increment by 32.
    # But rbx is callee-saved. We can use r13? Or just use rcx and multiply by 32 with shift in addressing?
    # Actually we can do: vmovupd (%rsi,%rcx,8) if we make rcx count double elements? 
    # Let's re-read plan: "rcx – inner loop index (used for both vector and scalar loops)"
    # It says "vmovupd ymm5, [rsi + rcx*32]". In AT&T, that's 32(%rsi,%rcx,8)? No, scale max 8.
    # So we need to do: vmovupd (%rsi,%rcx,8) with rcx scaled by 4? Not directly.
    # Option: keep rcx as element index (0,4,8,...). Then offset = rcx*8 bytes. Scale 8 works.
    # Then vector loop increments rcx by 4. Scalar loop continues from rcx.
    # That's better! Let's adopt that.

    # Revised plan: rcx = element index (0 to n-1). Vector loop: rcx < num_vectors*4, step 4.
    # But then num_vectors = n/4. We can compare rcx with r12*4? Or keep a limit.
    # Let's compute vector_limit = r12 * 4 (in elements). Store in a register? We can use r12 as limit in elements? 
    # r12 currently holds n/4. We can shift left by 2: r12 = n/4 * 4 = n - n%4. But we need r12 later? 
    # We can compute vector_limit in a register, say r11? But r11 is row stride. 
    # Let's use r13 for vector_limit (callee-saved? r13 is callee-saved). We pushed only r12. 
    # We can push r13 as well, or use a register that's not callee-saved? All others are used.
    # Actually we can avoid extra register by comparing rcx with r10 (n) but vector loop only up to n - n%4.
    # We can do: vector loop condition: rcx < (n & ~3). Compute that once.
    # Let's compute vector_limit = n & ~3 in r12? But we need n/4 for something? Not really.
    # We can just compute vector_limit = n & -4 (i.e., n & ~3) and store in r12 (overwriting n/4).
    # Since we don't need n/4 after that. So:
    #   movq %r10, %r12
    #   andq $-4, %r12   # r12 = n rounded down to multiple of 4
    # Then vector loop: rcx < r12, step 4.
    # Scalar loop: rcx from r12 to n-1.
    # This is simpler and uses no extra registers.

    # Let's restart the register allocation with this change.

    # I'll rewrite the function from scratch with this corrected addressing.

    # But the user said "Implement this plan. If you find a mistake in it, fix the mistake in your code."
    # The plan has a mistake in addressing (scale 32 not possible). I must fix it.
    # I'll keep the overall structure but adjust addressing.

    # Let me write the corrected version now.

    # We are already in the middle of writing. I'll discard the above and write the full correct code below.

    # Actually, I'll just write the complete correct assembly in the final answer.
    # The code block below will be the final version.

    # But the system expects me to output the code block now. I'll write it properly.

    # Let's do it step by step in the final answer.

    # Since I'm in the reasoning, I'll outline the corrected code here, then output in final.

    # Corrected register allocation:
    # r10 = n
    # r11 = row_stride = n*8
    # r12 = vector_limit = n & ~3 (multiple of 4)
    # rax = i
    # rsi = current A row
    # rdx = current B row
    # r8  = x base
    # r9  = current y pointer
    # rcx = inner element index (0,4,8,... then scalar)
    # xmm0 = alpha, xmm1 = beta
    # ymm2, ymm3 = vector accumulators
    # xmm7, xmm8 = scalar accumulators

    # Prologue: push r12 (callee-saved)
    # Compute r11 = n*8
    # Compute r12 = n & -4
    # Outer loop i=0..n-1
    #   zero accumulators
    #   rcx = 0
    #   vector_loop: while rcx < r12
    #       vmovupd (rsi,rcx,8), %ymm5
    #       vmovupd (rdx,rcx,8), %ymm6
    #       vmovupd (r8,rcx,8), %ymm4
    #       vmulpd %ymm4, %ymm5, %ymm5
    #       vmulpd %ymm4, %ymm6, %ymm6
    #       vaddpd %ymm5, %ymm2, %ymm2
    #       vaddpd %ymm6, %ymm3, %ymm3
    #       addq $4, %rcx
    #   scalar_loop: while rcx < r10
    #       movsd (rsi,rcx,8), %xmm5
    #       movsd (rdx,rcx,8), %xmm6
    #       movsd (r8,rcx,8), %xmm4
    #       mulsd %xmm4, %xmm5
    #       mulsd %xmm4, %xmm6
    #       addsd %xmm5, %xmm7
    #       addsd %xmm6, %xmm8
    #       incq %rcx
    #   horizontal reduction of ymm2 -> xmm2
    #   horizontal reduction of ymm3 -> xmm3
    #   addsd %xmm7, %xmm2
    #   addsd %xmm8, %xmm3
    #   mulsd %xmm0, %xmm2
    #   mulsd %xmm1, %xmm3
    #   addsd %xmm3, %xmm2
    #   movsd %xmm2, (%r9)
    #   advance rsi, rdx by r11; r9 += 8
    #   inc rax; loop

    # Epilogue: pop r12; ret

    # This is correct and uses only scale 8 addressing.

    # Now I'll write the actual assembly code in the final block.

    # But note: the plan originally used r12 for n/4 and saved it. Now r12 is vector_limit, still callee-saved? 
    # We can use r12 without saving if we don't need to preserve it? But r12 is callee-saved per ABI. 
    # We must save it if we modify it. We do modify it. So push r12 at start, pop at end.
    # However, we also use rbx? No. r13? No. So only r12 needs saving.

    # Let's write the code.

    # One more thing: horizontal reduction of ymm2 (4 doubles) to scalar.
    # Plan: vextractf128 xmm4, ymm2, 1; vaddpd xmm2, xmm2, xmm4; vpermilpd xmm4, xmm2, 1; vaddsd xmm2, xmm2, xmm4.
    # But vpermilpd with imm8=1 swaps the two doubles in xmm2? Actually vpermilpd xmm4, xmm2, 1: 
    #   xmm2 has two doubles: low and high. We want to add them. 
    #   vpermilpd $1, %xmm2, %xmm4 -> %xmm4 gets the high double in low position? 
    #   The immediate control: for each 64-bit lane, select from source. imm8[0] for lane0, imm8[1] for lane1.
    #   To swap, we want lane0 = source lane1, lane1 = source lane0. So imm8 = 0b10 = 2? 
    #   Actually vpermilpd: each 64-bit element selects from the corresponding 128-bit lane? 
    #   Wait, vpermilpd operates on 128-bit lanes separately? In AVX, vpermilpd operates on each 128-bit lane independently. 
    #   But we have only 128-bit xmm register. It has two doubles. The immediate bits: bit0 selects for first double (0=low, 1=high), bit1 selects for second double.
    #   To swap: we want first double = original second, second double = original first. So imm8 = 0b10 = 2.
    #   However, after vaddpd xmm2, xmm2, xmm4 (where xmm4 is high 128 of ymm2), xmm2 contains [sum0, sum1] where sum0 = low0+high0, sum1 = low1+high1.
    #   Then we want to add sum0 and sum1. So we can do vpermilpd $1, %xmm2, %xmm4? Let's check:
    #   If imm8 = 1 (binary 01): lane0 selects source lane1? Actually the encoding: for each destination lane i, the source lane is determined by bit i of imm8? 
    #   Intel manual: "Permute double-precision floating-point values in xmm2/m128 using controls from imm8 and store result in xmm1."
    #   For each 64-bit element in the destination, the source element is selected by the corresponding 2-bit field in imm8? 
    #   Actually for vpermilpd, the immediate is 8 bits, but only 2 bits are used for 128-bit version (two elements). 
    #   The two bits are bits 0 and 1. Bit 0 selects source for destination element 0, bit 1 selects source for destination element 1.
    #   Source elements are 0 and 1. So to swap: dest0 = src1, dest1 = src0 => imm8 = 0b10 = 2.
    #   But many examples use vpermilpd $1, %xmm, %xmm to move high to low? Let's test: 
    #   If imm8=1 (01): dest0 = src1? Because bit0=1 -> select src1. dest1 = src0? Because bit1=0 -> select src0. That swaps! 
    #   Wait: bit0 is for dest0, bit1 for dest1. If bit0=1, dest0 = src1. If bit1=0, dest1 = src0. So imm8=1 (binary 01) gives swap? 
    #   Actually binary 01 means bit0=1, bit1=0. Yes, that swaps. So imm8=1 works.
    #   So vpermilpd $1, %xmm2, %xmm4 swaps the two doubles. Then vaddsd adds low of xmm2 and low of xmm4 (which is high of xmm2).
    #   That matches the plan: vpermilpd xmm4, xmm2, 1.
    #   Good.

    # Also, we need to ensure we use VEX-encoded instructions (AVX). The assembler will handle that with 'v' prefix.

    # Now, write the code.

    # I'll output the final code block now.
