    .text
    .globl dot
    .type dot, @function

dot:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r12    # n
    movq    %rsi, %r13    # x
    movq    %rdx, %r14    # y

    # Initialize accumulator to zero
    vxorpd  %ymm0, %ymm0, %ymm0

    # Main vectorized loop: process 4 doubles at a time
.Lmain_loop:
    cmpq    $4, %r12
    jb      .Ltail

    # Load 4 doubles from x and y
    vmovupd (%r13), %ymm1
    vmovupd (%r14), %ymm2

    # Multiply and add to accumulator
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # Advance pointers and decrement counter
    addq    $32, %r13
    addq    $32, %r14
    subq    $4, %r12
    jmp     .Lmain_loop

.Ltail:
    # Unpack the 4 lanes of ymm0 into scalar accumulators
    # ymm0 layout:
    # ymm0[0:63]   = lane 0
    # ymm0[64:127] = lane 1
    # ymm0[128:191] = lane 2
    # ymm0[192:255] = lane 3
    #
    # xmm0 = ymm0[0:127]  (lanes 0 and 1)
    # xmm8 = ymm0[128:255] (lanes 2 and 3)

    # Lane 0: low 64 bits of xmm0
    movsd   %xmm0, %xmm4

    # Lane 1: high 64 bits of xmm0
    # Use movq to extract the high 64 bits into a 64-bit GP register, then into xmm
    # Actually, we can use: movhpd source, dest where source is a 128-bit vector reg
    # But the syntax for movhpd with xmm operands in AT&T is: movhpd src_xmm, dst_xmm
    # Let's verify: Intel syntax is MOVHPD DEST, SRC. AT&T: movhpd src, dest.
    # If it failed before, maybe it needs a memory operand or a specific form?
    # Let's use a safer method: shift and mask, or use movq.
    # Actually, movhpd from a vector register to a vector register is valid in SSE2.
    # The error "operand type mismatch" might be due to assembler version or strictness.
    # Let's try an alternative: use permutes or explicit moves.
    # Method:
    # Lane 1 is the high 64 bits of xmm0.
    # We can do:
    #   movq    %xmm0, %rax       # Gets low 64 bits (Lane 0) - not what we want for Lane 1
    #   pshufd  ... ?
    
    # Let's stick to standard SSE2.
    # To get high 64 bits of %xmm0 into %xmm5:
    #   xorpd   %xmm5, %xmm5
    #   movhpd  %xmm0, %xmm5    # This should work. Why did it fail?
    
    # Let's check the GNU assembler manual or common practice.
    # Sometimes, `movhpd` requires the source to be a memory or a vector register.
    # Let's try using `movsd` with a shift trick or just `vextractf128` if we can get to the right place.
    # Wait, `vextractf128` extracts 128 bits.
    
    # Alternative approach for Lane 1:
    #   vpermilpd $1, %xmm0, %xmm5  # If AVX is available, this is clean.
    #   But we want to be safe. Let's use `movq` to a GP reg and then `movq` back?
    #   movq %xmm0, %rax  # No, that's low 64.
    #   To get high 64:
    #   movq %xmm0, %rax  # Low
    #   pshufd $0x31, %xmm0, %xmm5 # Swap halves? 
    #   Then movq %xmm5, %rax? No.
    
    # Let's try the explicit memory method if vector-to-vector movhpd is problematic.
    # But we don't want to use stack memory for this if avoidable.
    
    # Let's look at the error again: "operand type mismatch for `movhpd'".
    # In AT&T syntax, `movhpd` is `movhpd src, dest`.
    # If I write `movhpd %xmm0, %xmm5`, it should work.
    # Perhaps the assembler doesn't support `movhpd` with two XMM registers?
    # According to Intel SDM, MOVHPD (Move High Packed Double) can be register-to-register.
    # Let's try `vmovhpd`? No, `vmovhpd` is not an AVX instruction, it's SSE.
    
    # Let's use a different strategy to avoid potential assembler quirks with `movhpd` xmm->xmm.
    # We can use `vpermilpd` if we have AVX. Since we are already using AVX (vmovupd, etc.), we can use `vpermilpd`.
    # But `vpermilpd` is AVX, which we have.
    # However, to be strictly SSE2 compliant for the unpacking (in case AVX isn't fully preferred for this step, though we have it), let's use a method that definitely works.
    
    # Let's use `movq` to get the low 64 bits of the high 128 bits?
    # No.
    
    # Let's try this:
    # Lane 0: `movsd %xmm0, %xmm4` (Works, moves low 64)
    # Lane 1: We can move the high 64 bits of xmm0 to xmm5.
    #         `movhpd %xmm0, %xmm5` failed.
    #         Let's use:
    #         `xorpd %xmm5, %xmm5`
    #         `movhpd %xmm0, %xmm5` -> If this fails, maybe use `pshufd`?
    #         `pshufd $0x31, %xmm0, %xmm5` (Swaps the two doubles in xmm0 into xmm5).
    #         Then `movsd %xmm5, %xmm5`? No, we want just the high one.
    #         If we pshufd swap, xmm5 = [Lane1, Lane0].
    #         Then `movsd %xmm5, %xmm5` keeps Lane1? No, `movsd` moves the low double.
    #         So if xmm5 = [Lane1, Lane0], then `movsd %xmm5, %xmm5` would keep Lane1 in the low part?
    #         Wait, `movsd` copies the low 64 bits.
    #         If xmm5 has [Lane1, Lane0], the low 64 bits are Lane1.
    #         So:
    #           `pshufd $0x31, %xmm0, %xmm5` # xmm5 = [Lane1, Lane0]
    #           `movsd %xmm5, %xmm5`          # Doesn't change it, but ensures we treat it as scalar?
    #           Actually, we just need the value in xmm5. It's already there in the low 64 bits of the *swapped* register?
    #           No, `pshufd $0x31` puts element 1 (high) into element 0 (low) and element 0 into element 1.
    #           So xmm5[0] = xmm0[1] (Lane 1).
    #           So xmm5 now contains [Lane1, Lane0].
    #           When we use `addsd`, it uses the low 64 bits.
    #           So `addsd %xmm5, %xmm4` would add Lane1 to Lane0. Correct.
    
    # So for Lane 1:
    #   pshufd $0x31, %xmm0, %xmm5
    
    # For Lane 2 and 3, we need the high 128 bits of ymm0.
    # vextractf128 $1, %ymm0, %xmm8  # Gets [Lane2, Lane3] into xmm8.
    # Lane 2 is low 64 of xmm8.
    #   movsd %xmm8, %xmm6
    # Lane 3 is high 64 of xmm8.
    #   pshufd $0x31, %xmm8, %xmm7
    #   (xmm7 now has [Lane3, Lane2] in low/high, we use low for addsd).

    # Let's rewrite the unpacking section with this logic.

    # Lane 0
    movsd   %xmm0, %xmm4

    # Lane 1: Swap halves of xmm0, so Lane 1 becomes low.
    pshufd  $0x31, %xmm0, %xmm5

    # Get high 128 bits of ymm0 into xmm8
    vextractf128 $1, %ymm0, %xmm8

    # Lane 2: Low 64 of xmm8
    movsd   %xmm8, %xmm6

    # Lane 3: Swap halves of xmm8, so Lane 3 becomes low.
    pshufd  $0x31, %xmm8, %xmm7

    # Tail loop: process remaining 0-3 elements
    movq    %r12, %r15    # r15 = number of remaining elements (0-3)

    # Handle tail cases explicitly
    cmpq    $3, %r15
    je      .Ltail_3

    cmpq    $2, %r15
    je      .Ltail_2

    cmpq    $1, %r15
    je      .Ltail_1

    # r15 == 0, skip to done
    jmp     .Ltail_done

.Ltail_3:
    # Process 3 tail elements
    # Element 0 -> Lane 0
    movsd   (%r13), %xmm3
    movsd   (%r14), %xmm2
    vmulsd  %xmm2, %xmm3, %xmm3
    addsd   %xmm3, %xmm4

    # Element 1 -> Lane 1
    movsd   8(%r13), %xmm3
    movsd   8(%r14), %xmm2
    vmulsd  %xmm2, %xmm3, %xmm3
    addsd   %xmm3, %xmm5

    # Element 2 -> Lane 2
    movsd   16(%r13), %xmm3
    movsd   16(%r14), %xmm2
    vmulsd  %xmm2, %xmm3, %xmm3
    addsd   %xmm3, %xmm6

    jmp     .Ltail_done

.Ltail_2:
    # Process 2 tail elements
    # Element 0 -> Lane 0
    movsd   (%r13), %xmm3
    movsd   (%r14), %xmm2
    vmulsd  %xmm2, %xmm3, %xmm3
    addsd   %xmm3, %xmm4

    # Element 1 -> Lane 1
    movsd   8(%r13), %xmm3
    movsd   8(%r14), %xmm2
    vmulsd  %xmm2, %xmm3, %xmm3
    addsd   %xmm3, %xmm5

    jmp     .Ltail_done

.Ltail_1:
    # Process 1 tail element
    # Element 0 -> Lane 0
    movsd   (%r13), %xmm3
    movsd   (%r14), %xmm2
    vmulsd  %xmm2, %xmm3, %xmm3
    addsd   %xmm3, %xmm4

.Ltail_done:
    # Final summation: combine the 4 partial sums
    addsd   %xmm5, %xmm4    # xmm4 = lane0 + lane1
    addsd   %xmm7, %xmm6    # xmm6 = lane2 + lane3
    addsd   %xmm6, %xmm4    # xmm4 = (lane0+lane1) + (lane2+lane3)

    # Move result to xmm0 for return
    movsd   %xmm4, %xmm0

    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp

    ret

    .size dot, .-dot
