    .section .text
    .globl scal
    .type scal, @function

scal:
    # rdi: n
    # xmm0: a
    # rsi: x (pointer)
    
    # Move n to rcx for loop counting
    movq    %rdi, %rcx
    # rsi already has x pointer
    # xmm0 already has a
    
    # Broadcast a to ymm1 for use in vector loop
    # a is constant, so broadcast once before the loop
    vbroadcastsd  %xmm0, %ymm1
    
    # Check if rcx < 4, if so skip to tail
    cmpq    $4, %rcx
    jl      .Ltail       # If rcx < 4, go to tail
    
    .Lvec_loop:
    # Load 4 doubles from [rsi] into ymm0 (unaligned)
    vmovupd   (%rsi), %ymm0
    
    # Multiply by ymm1 (which has a broadcast)
    vmulpd    %ymm1, %ymm0, %ymm0
    
    # Store back to [rsi]
    vmovupd   %ymm0, (%rsi)
    
    # Advance pointer by 32 bytes
    addq      $32, %rsi
    
    # Decrement count by 4
    subq      $4, %rcx
    
    # Check if we still have at least 4 elements
    cmpq      $4, %rcx
    jge       .Lvec_loop
    
    # At this point, rcx is between 0 and 3
    .Ltail:
    # Handle remaining elements (0 to 3) in scalar fashion
    # If rcx == 0, we're done
    # If rcx >= 1, process one element
    # If rcx >= 2, process another
    # If rcx >= 3, process another
    
    # Process element 0 if rcx >= 1
    cmpq      $1, %rcx
    jl      .Ldone
    # Load double at [rsi]
    movsd     (%rsi), %xmm2
    mulsd     %xmm0, %xmm2
    movsd     %xmm2, (%rsi)
    addq      $8, %rsi
    subq      $1, %rcx
    
    # Process element 1 if rcx >= 1 (original count >= 2)
    cmpq      $1, %rcx
    jl      .Ldone
    movsd     (%rsi), %xmm2
    mulsd     %xmm0, %xmm2
    movsd     %xmm2, (%rsi)
    addq      $8, %rsi
    subq      $1, %rcx
    
    # Process element 2 if rcx >= 1 (original count >= 3)
    cmpq      $1, %rcx
    jl      .Ldone
    movsd     (%rsi), %xmm2
    mulsd     %xmm0, %xmm2
    movsd     %xmm2, (%rsi)
    addq      $8, %rsi
    subq      $1, %rcx
    
    .Ldone:
    # Reset upper bits of xmm registers that we used
    # This is important for SSE2 state compatibility
    # ymm0 was used, which affects xmm0-xmm3 upper bits
    # We need to zero out the upper 128 bits of ymm registers we used
    # Actually, per ABI, we just need to ensure that if we used YMM registers,
    # the upper bits are zeroed or we restore state
    # Since we're using AVX, the caller expects YMM registers to be left in
    # the state they expect. The simplest is to zero the upper bits of 
    # any YMM registers we clobbered.
    # We used ymm0 and ymm1. Let's zero the upper bits of ymm0 and ymm1
    # by XORing them with themselves (which zeros the whole register)
    # But wait - that would zero the lower 128 bits too, which might be
    # expected to be preserved? No - xmm0-xmm7 are caller-saved, so we can
    # clobber them. But the issue is that when mixing SSE2 and AVX, the
    # upper 128 bits of XMM registers (when accessed as XMM) must be zero
    # if the program was compiled with SSE2.
    
    # Actually, the real issue: we're using AVX instructions which operate
    # on YMM registers. The upper 128 bits of ymm0 and ymm1 were set by
    # vmovupd and vbroadcastsd. But when other SSE2 code (or the caller)
    # accesses these as XMM registers, they might see garbage in the upper
    # 128 bits if the state is not clean.
    
    # The standard approach is to use vzeroupper at the end if we used
    # AVX instructions, which zeros the upper 128 bits of all YMM registers.
    vzeroupper
    
    ret
    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
