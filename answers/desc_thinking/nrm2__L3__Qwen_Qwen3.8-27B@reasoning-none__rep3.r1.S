    .globl nrm2
    .type nrm2, @function

nrm2:
    # %rdi = n, %rsi = x
    # Result in %xmm0
    
    # Save callee-saved registers we use
    pushq   %r12
    pushq   %r13
    pushq   %rbx
    
    movq    %rdi, %r12          # r12 = n
    movq    %rsi, %r13          # r13 = x
    
    # Pass 1: find max |x[i]|
    xorps   %xmm0, %xmm0        # max_val = 0.0
    xorq    %rbx, %rbx          # i = 0
    movq    %r12, %rax          # limit = n
    
.Lp1:
    movsd   (%r13,%rbx,8), %xmm1
    # mask the sign bit to get absolute value
    xorps   %xmm1, %xmm1
    # Actually, better to use a mask constant
    # Load a sign mask: 0x7FFFFFFFFFFFFFFF
    # We can construct it or load from memory
    # For simplicity, use a sequence to get abs:
    # Actually, let's use a different approach: 
    # We can use the sign bit mask. Let's load it.
    # But loading a constant each time is wasteful. 
    # Alternative: use maxpd with the value and its negation? No.
    # Let's just use a hardcoded mask via a static variable.
    # Actually, we can use the fact that for doubles, the sign bit is bit 63.
    # We can XOR with a mask. Let's define a static mask.
    
    # Let me restructure: define a static mask for double sign bit.
    # 0x7FFFFFFFFFFFFFFF
    
    # Actually, a simpler approach for absolute value:
    # Use the instruction 'andps' with a mask.
    # We need the mask value. Let's put it in a static variable.
    # But since we can't easily do that without extra memory, let's use:
    # movsd from the x array, then:
    # We can compute abs by: if negative, negate.
    # Or we can use: 
    #   xorps with a mask. The mask for double is 0x7FFFFFFFFFFFFFFF.
    # Let's define it statically.
    
    # I'll add a static mask at the end.
    # For now, let me use a different approach in the loop:
    # Actually, let's just compute abs by checking the sign and negating if needed.
    # But that's branchy. Let's use the mask approach with a static variable.
    
    # Let me rewrite the loop to use a static mask.
    
    # Actually, I'll just define the mask at the end as a .quad
    # and reference it.
    
    # Let's use:
    # movsd (%r13,%rbx,8), %xmm1
    # Load mask into xmm2
    # andps %xmm2, %xmm1  -- but andps works on packed, should work on one double
    # Actually, andps masks all 32-bit lanes. For a single double (64 bits), 
    # we need to mask the upper 32 bits too. The mask 0x7FFFFFFFFFFFFFFF in 
    # 64-bit is: lower 32 bits = 0xFFFFFFFF, upper 32 bits = 0x7FFFFFFF.
    # andps operates on 32-bit chunks. So if we put the mask in xmm2 as a 
    # double (which has bits 63..0 = 0x7FFFFFFFFFFFFFFF), then:
    #   xmm2 bits 63:32 = 0x7FFFFFFF
    #   xmm2 bits 31:0  = 0xFFFFFFFF
    # andps %xmm2, %xmm1 will:
    #   xmm1 bits 63:32 = xmm1[63:32] AND 0x7FFFFFFF (clears sign bit)
    #   xmm1 bits 31:0  = xmm1[31:0] AND 0xFFFFFFFF (unchanged)
    # That's correct!
    
    # Let me reload the mask each time from a static location.
    
    movq    $0x7FFFFFFFFFFFFFFF, %xmm2   # Hmm, can't load directly into xmm like this
    
    # Actually, in AT&T syntax for x86-64, we can use:
    #   movabs $0x7FFFFFFFFFFFFFFF, %r8
    #   movq   %r8, %xmm2
    # Or use a static variable.
    
    # Let's use a static variable for the mask.
    
    movaps  .Lsignmask(%rip), %xmm2
    andps   %xmm2, %xmm1
    maxpd   %xmm0, %xmm1
    movaps  %xmm1, %xmm0
    incq    %rbx
    cmpq    %rax, %rbx
    jl      .Lp1
    
    # If max == 0, return 0
    xorps   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jz      .Lret0
    
    # Pass 2: sum += (x[i] / max)^2
    xorps   %xmm1, %xmm1        # sum = 0.0
    xorq    %rbx, %rbx          # i = 0
    movq    %r12, %rax          # limit = n
    
.Lp2:
    movsd   (%r13,%rbx,8), %xmm2
    # xmm2 = x[i] / max
    divsd   %xmm0, %xmm2
    # xmm2 = (x[i]/max)^2
    mulsd   %xmm2, %xmm2
    # sum += xmm2
    addsd   %xmm2, %xmm1
    incq    %rbx
    cmpq    %rax, %rbx
    jl      .Lp2
    
    # result = max * sqrt(sum)
    sqrtsd  %xmm1, %xmm1
    mulsd   %xmm0, %xmm1
    movapd  %xmm1, %xmm0        # return in xmm0
    popq    %rbx
    popq    %r13
    popq    %r12
    ret
    
.Lret0:
    xorps   %xmm0, %xmm0
    popq    %rbx
    popq    %r13
    popq    %r12
    ret
    
    .size nrm2, .-nrm2

    .section .rodata
    .align 16
.Lsignmask:
    .quad   0x7FFFFFFFFFFFFFFF
    .section .text
