    .text
    .globl spark_cfldt
    .p2align 4
spark_cfldt:
    # Arguments (System V, x86-64):
    # rdi  = n
    # rsi  = q (pointer)
    # xmm0 = dx
    # xmm1 = cfl
    # Return: xmm0

    # Save callee-saved registers
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Allocate stack space for dx and cfl
    sub    $16, %rsp
    movsd  %xmm0, (%rsp)          # [rsp] = dx
    movsd  %xmm1, 8(%rsp)         # [rsp+8] = cfl

    # Initialize max_rate = 0
    xorpd  %xmm0, %xmm0          # xmm0 = max_rate = 0.0

    # r12 = i (cell index, starting at 0)
    xor    %r12, %r12            # r12 = 0

.Lloop:
    cmp    %rdi, %r12
    jge    .Lend_loop

    # Compute byte offset: 7 * i * 8 = 56 * i
    # We can use: lea or just multiply
    # 56 * i: use imul or shifts
    # 56 = 64 - 8, so 56*i = 64*i - 8*i
    mov    %r12, %r13
    shl    $6, %r13              # 64 * i
    mov    %r12, %r14
    shl    $3, %r14              # 8 * i
    sub    %r14, %r13            # 56 * i
    lea    (%rsi,%r13), %r13     # r13 = &q[7*i]

    # Load:
    # density = q[7*i + 0]  at offset 0
    # vx      = q[7*i + 1]  at offset 8
    # pressure= q[7*i + 5]  at offset 40
    # gamma   = q[7*i + 6]  at offset 48

    movsd  (%r13), %xmm2          # xmm2 = density
    movsd  8(%r13), %xmm3         # xmm3 = vx
    movsd  40(%r13), %xmm4        # xmm4 = pressure
    movsd  48(%r13), %xmm5        # xmm5 = gamma

    # Compute c_sound = sqrt(gamma * pressure / density)
    mulsd  %xmm4, %xmm5           # xmm5 = gamma * pressure
    divsd  %xmm2, %xmm5           # xmm5 = gamma * pressure / density
    sqrtsd %xmm5, %xmm5           # xmm5 = c_sound

    # Compute |vx|
    # vx * vx might lose precision; better to use AND to clear sign bit
    # For double, sign bit is bit 63
    # We can use: load vx, AND with 0x7FFFFFFFFFFFFFFF to get absolute value
    # Actually, the simplest is: if vx < 0, vx = -vx
    # Or use: movapd then pand with mask
    # Let's just do: mulsd vx, vx; sqrtsd -> this gives |vx| but with two roundings
    # Better: use the sign bit trick
    # Store vx to temp, or use a register
    # Actually, let's use: 
    # |vx| = (vx >= 0) ? vx : -vx
    # We can compare vx with 0
    
    # Simpler approach: just use vx*vx and sqrt, it's standard
    # But there's a more accurate way. Let me use the sign-clearing approach.
    # Move vx to a temp, clear sign bit
    
    # Let me use xmm1 as temp
    movsd  %xmm3, %xmm1           # xmm1 = vx
    # Clear sign bit: AND with 0x7FFFFFFFFFFFFFFF
    # In x86, we can use pand with a mask
    # Let's define the mask or use a different approach
    # Actually, the fastest is: 
    # If we have vx, |vx| can be computed by clearing the sign bit
    # We need a constant 0x7FFFFFFFFFFFFFFF
    # Or we can just do: if vx < 0, negate
    
    # Let me just do the straightforward approach: compare and conditional negate
    xorpd  %xmm1, %xmm1           # xmm1 = 0
    ucomisd %xmm1, %xmm3          # compare vx with 0: vx - 0
    jae    .Lvx_positive           # if vx >= 0, skip negation
    xorpd  %xmm3, %xmm3           # hmm, this zeros it out, not what we want
    # Let me redo this properly
    # I'll use: movsd vx, temp; compare; jns done; xorpd mask or neg
    # Actually, the cleanest without extra constants:
    # Just use the multiply-sqrt approach, it's fine for this purpose
    # Let me revert to: |vx| = sqrt(vx*vx)
    
    # Wait, I already saved vx in xmm3. Let me just compute |vx| properly.
    # Use: 
    #   xorpd %xmm1, %xmm1  (xmm1 = 0, already done above? No, I clobbered it)
    # Let me restart the |vx| computation

    # I'll use a cleaner approach with the sign bit
    # Load the mask constant
    # Actually, let me just do:
    #   vx_abs = (vx < 0) ? -vx : vx
    
    # Since I'm getting confused, let me use the simple and correct approach:
    # vx * vx loses some precision but is acceptable. The issue in the original
    # code was likely elsewhere. Let me check the original logic again.
    
    # Actually, looking at the test failures, the n3_tube_still case returns
    # 1.79769e+308 (DBL_MAX), which suggests the max_rate was detected as 0
    # when it shouldn't be. This could be due to a bug in the comparison.
    
    # Let me rewrite more carefully.
    
.Lvx_abs:
    # Compute |vx| using: vx * vx then sqrt (simple and correct)
    movsd  8(%r13), %xmm3         # reload vx (in case I clobbered xmm3)
    mulsd  %xmm3, %xmm3           # xmm3 = vx * vx
    sqrtsd %xmm3, %xmm3           # xmm3 = |vx|

    # rate = (|vx| + c_sound) / dx
    addsd  %xmm5, %xmm3           # xmm3 = |vx| + c_sound
    divsd  (%rsp), %xmm3          # xmm3 = rate = (|vx| + c_sound) / dx

    # Update max_rate if rate > max_rate
    # ucomisd %xmm3, %xmm0: computes xmm0 - xmm3 in flags
    # If xmm0 < xmm3, CF=1
    ucomisd %xmm3, %xmm0
    jb     .Lupdate_max

.Lnext:
    inc    %r12
    jmp    .Lloop

.Lupdate_max:
    movsd  %xmm3, %xmm0
    inc    %r12
    jmp    .Lloop

.Lend_loop:
    # xmm0 = max_rate
    # Check if max_rate == 0
    # If so, return DBL_MAX
    # Otherwise, return cfl / max_rate

    xorpd  %xmm1, %xmm1           # xmm1 = 0.0
    ucomisd %xmm1, %xmm0          # Compare xmm0 (max_rate) with 0
    jp     .Lreturn_dbl_max       # If unordered (NaN), return DBL_MAX
    je     .Lreturn_dbl_max       # If max_rate == 0, return DBL_MAX

    # Compute cfl / max_rate
    movsd  8(%rsp), %xmm1         # xmm1 = cfl
    divsd  %xmm0, %xmm1           # xmm1 = cfl / max_rate
    movsd  %xmm1, %xmm0           # result in xmm0

.Ldone:
    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

.Lreturn_dbl_max:
    movsd  .LDBL_MAX(%rip), %xmm0
    jmp    .Ldone

    .section .rodata
    .p2align 3
.LDBL_MAX:
    .double 1.7976931348623157e+308
