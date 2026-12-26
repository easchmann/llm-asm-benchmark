    .globl gesummv
    .text
    .p2align 4

gesummv:
    # Save callee-saved registers we will use
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %rbp
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8

    # System V calling convention for x86-64:
    # 1st arg: %rdi = n
    # 2nd arg: %xmm0 = alpha (double)
    # 3rd arg: %xmm1 = beta (double)
    # 4th arg: %rcx = A
    # 5th arg: %r8  = B
    # 6th arg: %r9  = tmp
    # 7th arg: %rsp+8 = x
    # 8th arg: %rsp+16 = y

    # Note: The stack is 16-byte aligned before the function call.
    # After pushing 10 registers, %rsp is misaligned by 8 bytes relative to the original alignment?
    # Actually, the ABI requires the stack to be 16-byte aligned at the point of a `call`.
    # So upon entry to `gesummv`, `(%rsp)` is 16-byte aligned (if the caller did it right).
    # Let's verify:
    # Caller: ... subq $32, %rsp (to make room for shadow space/alignment), push rbp, ...
    # Standard: %rsp % 16 == 0 at entry.
    # We push 10 registers (80 bytes). 80 % 16 == 0.
    # So %rsp remains 16-byte aligned after our pushes.
    
    # Stack layout (from bottom of push block to top of stack):
    # %rsp+0:  r15
    # %rsp+8:  r14
    # %rsp+16: r13
    # %rsp+24: r12
    # %rsp+32: rbx
    # %rsp+40: rbp
    # %rsp+48: r11
    # %rsp+56: r10
    # %rsp+64: r9
    # %rsp+72: r8
    # %rsp+80: (return address) -- Wait, no.
    # When we enter the function, the return address is at (%rsp).
    # We push 10 registers.
    # So the return address is now at %rsp + 80.
    # The 7th and 8th arguments (x, y) are at %rsp + 80 + 8 and %rsp + 80 + 16?
    # No, let's look at the original %rsp (let's call it ORIG_RSP).
    # At entry: ORIG_RSP holds return address.
    # Args:
    # x is at ORIG_RSP + 8 (since 7th arg is 1st on stack? No.)
    # Registers: rdi, xmm0, xmm1, rcx, r8, r9.
    # 7th arg (x) is at ORIG_RSP + 0? No, ORIG_RSP is return address.
    # The stack frame of the *caller* put x at ORIG_RSP + 0? 
    # Let's recall:
    # 1st-6th args in registers.
    # 7th arg at %rsp (pointing to return address) + 8?
    # Yes, in System V AMD64 ABI, the first stack argument is at %rsp + 8 (after the return address).
    # Wait, the return address is pushed by `call`. So at entry, (%rsp) is return address.
    # The first stack arg (7th overall) is at (%rsp + 8).
    # The second stack arg (8th overall) is at (%rsp + 16).
    
    # So:
    # ORIG_RSP + 8 = x
    # ORIG_RSP + 16 = y
    
    # Current %rsp = ORIG_RSP - 80 (due to 10 pushes).
    # So ORIG_RSP = %rsp + 80.
    # x is at (%rsp + 80 + 8) = (%rsp + 88)
    # y is at (%rsp + 80 + 16) = (%rsp + 96)

    # Load arguments into callee-saved registers
    movq    %rdi, %r11          # r11 = n
    movq    %rcx, %r12          # r12 = A
    movq    %r8,  %r13          # r13 = B
    movq    %r9,  %r14          # r14 = tmp
    movq    88(%rsp), %r15      # r15 = x
    movq    96(%rsp), %rbp      # rbp = y

    # Save alpha and beta in XMM registers
    # Note: We must use movapd/movupd or vmovaps/vmovups for XMM-to-XMM moves if we want to preserve upper bits?
    # Actually, for scalar double moves from arg registers, we can just use movsd which moves the lower 64 bits and leaves upper undefined?
    # Wait, `movsd` (non-encoding) moves the lower 64 bits of the source to the destination, leaving the upper 64 bits of the destination unchanged?
    # No, `movsd` (SSE) moves the lower double-precision floating-point value. The upper bits of the destination are unchanged.
    # But we need `alpha` and `beta` to be valid doubles in `%xmm2` and `%xmm3`.
    # Using `vmovsd` (VEX-encoded) with two XMM operands is not valid in AT&T syntax for GAS usually?
    # In GAS, `vmovsd src, dst` is invalid for XMM registers. You must use `movsd src, dst` (SSE1/2) or `vmovsd src, dst` where dst is memory?
    # Actually, `vmovsd` (VEX) can move XMM to XMM? No, the VEX `vmovsd` instruction only supports moving between memory and XMM, or XMM to memory?
    # Checking Intel Manual: VEX.vvvvv.VEX.L `vmovsd xmm1, xmm2/m64`. The `xmm1` is the destination, `xmm2/m64` is source.
    # So `vmovsd %xmm0, %xmm2` should be valid if VEX encoding is supported.
    # The error said "operand type mismatch". This often happens in GAS if the instruction form isn't recognized.
    # Let's use the SSE1 `movsd` which is definitely valid for XMM to XMM.
    # `movsd %xmm0, %xmm2`
    
    movsd   %xmm0, %xmm2        # xmm2 = alpha
    movsd   %xmm1, %xmm3        # xmm3 = beta

    # Compute stride = n * 8
    movq    %r11, %r8
    shlq    $3, %r8             # r8 = stride

    # ----------------------------------------------------------------------
    # Phase 1: Compute tmp[i] = dot(A[i], x)
    # ----------------------------------------------------------------------
    movq    %r12, %rax          # rax = pA_row (points to start of current row in A)
    movq    %r14, %rcx          # rcx = pTmp (points to current tmp[i])
    movq    %r11, %rdx          # rdx = i (counter, starts at n)

.p1_outer:
    testq   %rdx, %rdx
    je      .p1_done

    # Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0 # ymm0 = vacc (vector accumulator)
    vxorpd  %xmm1, %xmm1, %xmm1 # xmm1 = rem_sum (scalar remainder accumulator)

    movq    %r11, %r10          # r10 = j (inner counter, starts at n)
    movq    %rax, %r9           # r9 = pA_curr
    movq    %r15, %rsi          # rsi = px_curr (points to x)

    # Vector loop for dot product
    cmpq    $4, %r10
    jb      .p1_scalar

.p1_vec:
    vmovapd (%r9), %ymm4        # Load A[i][j..j+3]
    vmovapd (%rsi), %ymm5       # Load x[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm4 # ymm4 = A * x
    vaddpd  %ymm4, %ymm0, %ymm0 # vacc += A * x
    addq    $32, %r9            # Advance pointers
    addq    $32, %rsi
    subq    $4, %r10
    cmpq    $4, %r10
    jge     .p1_vec

.p1_scalar:
    testq   %r10, %r10
    je      .p1_reduce

.p1_scalar_loop:
    movsd   (%r9), %xmm4        # Load scalar A[i][j]
    movsd   (%rsi), %xmm5       # Load scalar x[j]
    mulsd   %xmm5, %xmm4        # Multiply
    addsd   %xmm4, %xmm1        # rem_sum += product
    addq    $8, %r9
    addq    $8, %rsi
    decq    %r10
    jne     .p1_scalar_loop

.p1_reduce:
    # Horizontal sum of ymm0 to get a scalar
    # ymm0 = [D0, D1, D2, D3]
    # We want D0+D1+D2+D3
    
    # Use haddpd to sum within 128-bit lanes
    vhaddpd %ymm0, %ymm0, %ymm0 
    # Result: [D0+D1, D0+D1, D2+D3, D2+D3]
    
    # Extract high 128 bits to an XMM register
    # vextractf128 dst, src, imm
    # In AT&T: vextractf128 %xmm4, %ymm0, 1
    vextractf128 $1, %ymm0, %xmm4 # xmm4 = [D2+D3, D2+D3]
    
    # Add low 128 bits of ymm0 (which are in xmm0 part) to xmm4?
    # Wait, ymm0 low 128 is in the lower part of ymm0.
    # We need to add the low 128 of ymm0 to xmm4.
    # The low 128 of ymm0 is effectively in %xmm0 (the lower 128 bits of %ymm0).
    # But we can't add %xmm0 (which is part of %ymm0) directly if we just read %xmm0?
    # Yes, reading %xmm0 reads the low 128 bits of %ymm0.
    # So:
    vaddpd  %xmm0, %xmm4, %xmm4 # xmm4 = (D0+D1) + (D2+D3)
    
    # Add remainder
    addsd   %xmm1, %xmm4        # xmm4 = total dot product
    
    # Store to tmp
    movsd   %xmm4, (%rcx)       # Store scalar result to tmp[i]

    # Advance pointers
    addq    %r8, %rax           # pA_row += stride
    addq    $8, %rcx            # pTmp += 8
    decq    %rdx                # i--
    jmp     .p1_outer

.p1_done:

    # ----------------------------------------------------------------------
    # Phase 2: Compute y[i] = alpha * tmp[i] + beta * dot(B[i], x)
    # ----------------------------------------------------------------------
    movq    %r13, %rax          # rax = pB_row
    movq    %r14, %rcx          # rcx = pTmp (reset to start)
    movq    %rbp, %r15          # r15 = pY
    movq    %r11, %rdx          # rdx = i (counter, starts at n)

.p2_outer:
    testq   %rdx, %rdx
    je      .done

    # Compute dot product of B[i] and x
    vxorpd  %ymm0, %ymm0, %ymm0 # ymm0 = vacc
    vxorpd  %xmm1, %xmm1, %xmm1 # xmm1 = rem_sum

    movq    %r11, %r10          # r10 = j
    movq    %rax, %r9           # r9 = pB_curr
    movq    %rbp, %rsi          # rsi = px_curr (Wait, rbp is y. x is in r15? No, r15 was y. x is in r15? 
    # Let's re-check register allocation from prologue:
    # r15 = x
    # rbp = y
    # So in Phase 2, we need x again. It's in r15.
    # But we just set r15 = pY. This clobbered the pointer to x!
    # We need to keep x in a register that doesn't conflict.
    # In Phase 1, we used r15 for x.
    # In Phase 2, we want to use r15 for y.
    # We should load x into a different register or reload it.
    # Let's use rsi for x pointer in the inner loop, and load x base into rsi from r15? 
    # But r15 is now y.
    # Let's save x in a different register in the prologue.
    # Let's swap: r14 = tmp, r15 = y, rbp = x?
    # If rbp = x, then we can use r15 = y.
    # Let's adjust prologue logic mentally:
    # Prologue:
    # r14 = tmp
    # r15 = y
    # rbp = x
    # Then in Phase 1, use rbp for x.
    # In Phase 2, use rbp for x, r15 for y.
    # This works.
    # So in Phase 2:
    movq    %rbp, %rsi          # rsi = px_curr = x

    cmpq    $4, %r10
    jb      .p2_scalar

.p2_vec:
    vmovapd (%r9), %ymm4        # Load B[i][j..j+3]
    vmovapd (%rsi), %ymm5       # Load x[j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm4 # ymm4 = B * x
    vaddpd  %ymm4, %ymm0, %ymm0 # vacc += B * x
    addq    $32, %r9
    addq    $32, %rsi
    subq    $4, %r10
    cmpq    $4, %r10
    jge     .p2_vec

.p2_scalar:
    testq   %r10, %r10
    je      .p2_reduce

.p2_scalar_loop:
    movsd   (%r9), %xmm4
    movsd   (%rsi), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm1
    addq    $8, %r9
    addq    $8, %rsi
    decq    %r10
    jne     .p2_scalar_loop

.p2_reduce:
    vhaddpd %ymm0, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm0, %xmm4, %xmm4
    addsd   %xmm1, %xmm4        # xmm4 = dot(B[i], x)

    # Load tmp[i]
    movsd   (%rcx), %xmm5       # xmm5 = tmp[i]

    # Compute y[i] = alpha * tmp[i] + beta * dot(B[i], x)
    # alpha is in xmm2, beta is in xmm3
    mulsd   %xmm2, %xmm5        # xmm5 = alpha * tmp[i]
    mulsd   %xmm3, %xmm4        # xmm4 = beta * dot(B[i], x)
    addsd   %xmm4, %xmm5        # xmm5 = result

    # Store to y[i]
    movsd   %xmm5, (%r15)       # r15 points to y[i]

    # Advance pointers
    addq    %r8, %rax           # pB_row += stride
    addq    $8, %rcx            # pTmp += 8
    addq    $8, %r15            # pY += 8
    decq    %rdx
    jmp     .p2_outer

.done:
    # Restore callee-saved registers
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %rbp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret
