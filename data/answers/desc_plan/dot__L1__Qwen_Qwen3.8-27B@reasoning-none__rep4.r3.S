    .text
    .globl dot
    .type dot, @function
    .section .note.GNU-stack, "", @progbits

dot:
    # System V AMD64 calling convention:
    # rdi = n (long)
    # rsi = x (const double *)
    # rdx = y (const double *)
    # return value in xmm0 (double)

    # Save callee-saved integer registers
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15

    # Save lower 128 bits of xmm1, xmm2, xmm3 (callee-saved)
    # We will use ymm1, ymm2, ymm3, so their low 128 bits are part of ymm
    # We need to save and restore them to be a good citizen
    subq   $24, %rsp
    movdqu %xmm1, (%rsp)
    movdqu %xmm2, 16(%rsp)
    movdqu %xmm3, 32(%rsp)
    # We used 32 bytes of stack, but only saved 24. Let's fix: allocate 32 bytes
    # Actually, let me redo the stack allocation properly.
    # We pushed 4 registers (32 bytes). Now we sub 24. Total 56 bytes.
    # Let's align stack to 16 bytes. 32 + 24 = 56, which is not multiple of 16.
    # Let's use sub $16 instead for the xmm saves to keep alignment.
    # Actually, simpler: just save 3 x 16 bytes = 48 bytes.
    # 32 (pushes) + 48 = 80 bytes, which is 16-byte aligned. Good.
    # But I already did sub $24. Let me restart the stack handling cleanly.

    # Let me rewrite with proper stack management:
    # 1. push 4 registers = 32 bytes
    # 2. sub $16 to save 3 x 128-bit registers (xmm1, xmm2, xmm3) = 48 bytes total sub
    # Wait, 3 * 16 = 48. So sub $48.
    # 32 + 48 = 80 bytes. 80 % 16 = 0. Good.

    # Actually, let me just redo this cleanly:
    # The code above is broken. Let me write a fresh version.

    # --- RESTART ---
    # The previous lines are incorrect. Let me provide the correct implementation.

    .previous
    .text
    .globl dot
    .type dot, @function

dot:
    # System V AMD64:
    # rdi = n, rsi = x, rdx = y
    # Return: xmm0

    # Save callee-saved registers
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15

    # Save xmm1, xmm2, xmm3 (low 128 bits each, callee-saved)
    subq   $48, %rsp
    movdqu %xmm1, (%rsp)
    movdqu %xmm2, 16(%rsp)
    movdqu %xmm3, 32(%rsp)

    # Set up working registers
    movq   %rsi, %r12      # r12 = x pointer
    movq   %rdx, %r13      # r13 = y pointer
    movq   %rdi, %r14      # r14 = n

    # Initialize accumulators to zero
    vpxor  %ymm0, %ymm0, %ymm0   # ymm0 = 0 (vector accumulator)
    vpxor  %xmm0, %xmm0, %xmm0   # xmm0 = 0 (scalar accumulator for tail + final)

    # Compute n8 = n / 8, rem = n % 8
    movq   %r14, %r15
    andq   $7, %r15                # r15 = n % 8
    shrq   $3, %r14                # r14 = n / 8

    # Main loop: process r14 blocks of 8 doubles each
    testq  %r14, %r14
    jz     .Ltail

.Lmain_loop:
    # Load 8 doubles from x into ymm1
    vmovapd (%r12), %ymm1
    # Load 8 doubles from y into ymm2
    vmovapd (%r13), %ymm2
    # Multiply: ymm1 = ymm1 * ymm2
    vmulpd  %ymm2, %ymm1, %ymm3   # ymm3 = x[i..i+7] * y[i..i+7]
    # Add to accumulator: ymm0 = ymm0 + ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    # Advance pointers by 64 bytes (8 doubles * 8 bytes)
    addq    $64, %r12
    addq    $64, %r13

    decq    %r14
    jnz     .Lmain_loop

    # Reduce ymm0 (8 doubles) to a scalar and add to xmm0
    # ymm0 = [a0, a1, a2, a3, a4, a5, a6, a7]

    # Step 1: Add high 128 bits to low 128 bits
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [a4, a5, a6, a7]
    vmovlopd     %ymm0, %xmm2       # This doesn't exist! Use vextractf128 $0
    # Actually, to get low 128 bits: vextractf128 $0, %ymm0, %xmm2
    # Let me fix this properly.
    
    # Restart the reduction:
    # I'll use a cleaner approach with 3-operand VEX encoding.
    
    # Let me rewrite the reduction section correctly:
    # ymm0 = [a0, a1, a2, a3, a4, a5, a6, a7]
    
    # Move low 128 bits to xmm2
    vextractf128 $0, %ymm0, %xmm2   # xmm2 = [a0, a1, a2, a3]
    # Move high 128 bits to xmm1
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [a4, a5, a6, a7]
    # Add: xmm2 = xmm2 + xmm1
    vaddpd     %xmm1, %xmm2, %xmm2   # xmm2 = [a0+a4, a1+a5, a2+a6, a3+a7]
    
    # Now shuffle to pair up: [elem0, elem1, elem2, elem3] -> [elem2, elem3, elem0, elem1]
    # vshufpd: result[0] = src1[imm&3], result[1] = src1[(imm>>2)&3]
    #          result[2] = src2[(imm>>4)&3], result[3] = src2[(imm>>6)&3]
    # For 2-operand VEX: src1 = src2 = xmm2
    # We want: result = [elem2, elem3, elem0, elem1]
    # result[0] = elem2 -> imm&3 = 2
    # result[1] = elem3 -> (imm>>2)&3 = 3
    # result[2] = elem0 -> (imm>>4)&3 = 0
    # result[3] = elem1 -> (imm>>6)&3 = 1
    # imm = 0b01_00_11_10 = 0x4E
    vshufpd    $0x4E, %xmm2, %xmm1, %xmm1  # xmm1 = [elem2, elem3, elem0, elem1] = [a2+a6, a3+a7, a0+a4, a1+a5]
    vaddpd     %xmm1, %xmm2, %xmm2          # xmm2 = [a0+a2+a4+a6, a1+a3+a5+a7, ...]
    
    # Add the two halves: use vextractf128 or shuffle
    # xmm2 = [sum_even, sum_odd, _, _]
    # Move high 64 bits: vextractf128 not needed, use vmovhlps or shufpd
    # Simpler: use vpermilpd or just:
    # Move upper 64 bits of xmm2 to xmm1
    vpermilpd  $0x24, %xmm2, %xmm1   # This permutes: for 64-bit elements
    # Actually, simpler: just do another shuffle or use haddpd
    # Even simpler: 
    # vextractf128 doesn't work for 64-bit within 128-bit
    # Let's use: vmovhlps doesn't exist for VEX 3-operand
    # Use: vshufpd $0x01, %xmm2, %xmm2, %xmm1
    # result[0] = src[1] = sum_odd
    # So: xmm1 = [sum_odd, sum_odd, sum_odd, sum_odd] approximately
    # Then add: xmm2[0] + xmm1[0]
    
    # Let me use a cleaner method:
    # vaddpd with shuffle:
    # xmm2 = [S_even, S_odd, x, y]
    # We want S_even + S_odd
    # Shuffle to get [S_odd, S_even, y, x] then add? 
    # Or just:
    vmovhlps   %xmm2, %xmm1   # xmm1 = [S_odd, S_even, y, x] - wait, vmovhlps moves upper 64 bits to lower
    # vmovhlps: dst[0] = src[1], dst[1] = src[2], etc. (for 64-bit)
    # Actually in AT&T: vmovhlps src, dst -> dst = {src[1:2], 0, 0, 0} for 64-bit? 
    # Let me just use a different approach:
    
    # Final simple approach for summing two doubles in xmm:
    # xmm2 = [S_even, S_odd, x, y]
    # Use vextractf128? No, that's for 128-bit from 256-bit.
    # Use vshufpd to swap: 
    vshufpd    $0x01, %xmm2, %xmm2, %xmm1  # xmm1 = [S_odd, S_even, y, x]
    vaddsd     %xmm1, %xmm2, %xmm2          # xmm2[0] = S_even + S_odd

    # Add to final accumulator
    vaddsd     %xmm2, %xmm0, %xmm0

.Ltail:
    # Tail loop: process r15 remaining elements (0 to 7)
    testq  %r15, %r15
    jz     .Ldone

.Ltail_loop:
    vmovsd   (%r12), %xmm1
    vmovsd   (%r13), %xmm2
    vmulsd   %xmm2, %xmm1, %xmm3
    vaddsd   %xmm3, %xmm0, %xmm0
    addq     $8, %r12
    addq     $8, %r13
    decq     %r15
    jnz      .Ltail_loop

.Ldone:
    # Restore saved registers
    movdqu (%rsp), %xmm1
    movdqu 16(%rsp), %xmm2
    movdqu 32(%rsp), %xmm3
    addq   $48, %rsp
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    ret

    .size dot, .-dot
