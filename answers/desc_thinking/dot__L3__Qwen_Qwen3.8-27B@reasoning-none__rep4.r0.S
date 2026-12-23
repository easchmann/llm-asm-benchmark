    .text
    .globl dot
    .type dot, @function

dot:
    # %rdi = n, %rsi = x, %rdx = y
    # Return in %xmm0
    
    movq    %rdi, %rcx          # counter
    vpxorq  %ymm5, %ymm5, %ymm5  # vector accumulator = 0
    
    # Main loop: process 4 doubles at a time
    jmp     .Ltest4
.Lloop4:
    vmovupd %ymm0, (%rsi)
    vmovupd %ymm1, (%rdx)
    vmulpd  %ymm1, %ymm0, %ymm2
    vaddpd  %ymm2, %ymm5, %ymm5
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx
.Ltest4:
    cmpq    $4, %rcx
    jge     .Lloop4
    
    # Remainder: rcx = 0, 1, 2, or 3
    # Use scalar double for each remaining element
    # We'll accumulate in ymm5 lane 0 only (since we do horizontal sum at end,
    # but that won't work... let me use separate scalar accum)
    
    # Actually, let me just use a separate scalar accumulator for the remainder
    # and add it to the horizontal sum of ymm5 at the end.
    
    vpxorpd %xmm0, %xmm0, %xmm0   # scalar remainder accumulator
    
    cmpq    $1, %rcx
    je      .Lrem1
    cmpq    $2, %rcx
    je      .Lrem2
    cmpq    $3, %rcx
    je      .Lrem3
    # rcx == 0: skip to final
    jmp     .Lfinal

.Lrem1:
    vmovsd  %xmm1, (%rsi)
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    jmp     .Lfinal

.Lrem2:
    vmovsd  %xmm1, (%rsi)
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    vmovsd  %xmm1, (%rsi)
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    jmp     .Lfinal

.Lrem3:
    vmovsd  %xmm1, (%rsi)
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    vmovsd  %xmm1, (%rsi)
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    vmovsd  %xmm1, (%rsi)
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    jmp     .Lfinal

.Lfinal:
    # Horizontal sum of ymm5 (4 lanes) + scalar remainder in xmm0 (lane 0)
    # ymm5 = [a, b, c, d]
    
    vextractf128 $0, %ymm5, %xmm1    # xmm1 = [a, b]
    vextractf128 $1, %ymm5, %xmm2    # xmm2 = [c, d]
    vaddpd     %xmm2, %xmm1, %xmm1   # xmm1 = [a+c, b+d]
    
    # Horizontal sum of xmm1: (a+c) + (b+d)
    vpermilpd  $1, %xmm1, %xmm2      # xmm2 = [b+d, a+c]
    vaddpd     %xmm2, %xmm1, %xmm1   # xmm1 = [total, total]
    
    # Add the scalar remainder
    vaddsd     %xmm0, %xmm1, %xmm1   # xmm1 lane 0 = total + remainder
    
    # Move to xmm0 for return
    vmovsd     %xmm1, %xmm0           # Wait, vaddsd only affects lane 0, but we want lane 0
    
    # Actually, vaddsd added to lane 0 of xmm1. So lane 0 of xmm1 has the answer.
    # We need to return in xmm0.
    movsd      %xmm1, %xmm0
    
    ret

    .size dot, .-dot
