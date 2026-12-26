.text
.globl trmm
.type trmm, @function

trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # On entry: rdi=m, rsi=n, rdx=A, rcx=B, xmm0=alpha
    movq    %rdi, %r11        # r11 = m
    movq    %rsi, %r12        # r12 = n  
    movq    %rdx, %r13        # r13 = A_base
    movq    %rcx, %r14        # r14 = B_base

    # Broadcast alpha to ymm0 (4 double lanes)
    # alpha is in xmm0. We need all 4 lanes of ymm0 to be alpha.
    vmovapd %xmm0, %ymm0
    # Actually, vmovapd from 64-bit to 256-bit doesn't broadcast. We need to do it properly.
    # Let's use a different approach:
    # xmm0 has alpha in low 64 bits, upper 64 bits are garbage.
    # We want all 4 double lanes = alpha.
    # Use vpermilpd to replicate, or use broadcast.
    # Simpler: load into a temporary, then use vpshufd? No, for doubles.
    # Let's use: vmovsd xmm0 -> xmm0 (ensure clean), then 
    # movhlps or similar? Actually, for 256-bit broadcast:
    # We can do: vpermilps/vpermilpd won't help directly.
    # Use: vbroadcastsd is for memory only.
    # Alternative: vmovapd xmm0 to xmm1, then set upper bits.
    # Actually, the cleanest way:
    # 1. vmovsd (%rsp), ... no.
    # Let me use a stack scratch:
    movsd   %xmm0, 0(%rsp)    # store alpha to stack
    vbroadcastsd 0(%rsp), %ymm0  # broadcast to all 4 lanes of ymm0
    # But wait, we need a 16-byte aligned stack location? vbroadcastsd requires 16-byte alignment.
    # Our stack might not be 16-byte aligned at this point.
    # Let's use a different approach without stack:
    
    # Reset: let's not use stack. Use register shuffling.
    # xmm0 = alpha in low 64 bits.
    # We want ymm0 = [alpha, alpha, alpha, alpha]
    # Step 1: Get both doubles in xmm0 to be alpha.
    # movhlps? Or: vextractf128 then vpermilpd?
    # Simpler: 
    # xmm0 has alpha in lower 64 bits. Upper 64 bits are unknown.
    # Use: vshufps? No, for doubles we can use:
    # 1. vmovapd xmm0, xmm1
    # 2. vpermilpd with immediate 0b1010 to swap within 128-bit? 
    #    vpermilpd $0b1010, xmm0, xmm1 -> xmm1 = [upper, lower] of xmm0
    #    But upper is garbage.
    # 
    # Let's just use a temporary and be careful:
    # Actually, the original approach with vinsertf128 was on the right track but had wrong operand sizes.
    # vinsertf128 takes 128-bit sources and 256-bit destination.
    # Correct: vinsertf128 $imm, xmm, xmm, ymm
    # So: 
    #   First, make sure xmm0 has alpha in both lower and upper 64-bit? No, just lower.
    #   vinsertf128 $0, %xmm0, %xmm0, %ymm0  -> ymm0 lower 128 = xmm0, upper 128 = old ymm0
    #   Then: vinsertf128 $1, %xmm0, %ymm0, %ymm0  -> ymm0 upper 128 = xmm0
    # But xmm0 upper 64 bits might be garbage. So we need to clean xmm0 first.
    
    # Clean approach:
    vmovsd  %xmm0, %xmm1       # xmm1 = alpha (lower 64 bits)
    vmovsd  %xmm1, %xmm1       # This doesn't clean upper bits.
    
    # Let me try yet another way: use a scalar multiply approach for alpha scaling,
    # or compute the full 128-bit with both doubles being alpha.
    # 
    # Actually, let's just use the stack with proper alignment.
    # The function entry should have 16-byte aligned stack. After 5 pushes (40 bytes), 
    # we're at offset 40 from original, so 16-byte alignment is broken (40 % 16 = 8).
    # Let's use an aligned stack area.
    
    # For simplicity and correctness, let's just use scalar operations for the alpha scaling,
    # or use a simpler broadcast method.
    
    # New plan: use vmulsd for scalar scaling, and for the vector part, 
    # we'll broadcast A[k][i] properly.
    
    # Let me fix the broadcast of A[k][i] and alpha properly.
    
    # For broadcasting a double to 4 lanes:
    # Load into xmm, then use vinsertf128 to fill 256 bits.
    # But we need the 128-bit xmm to have the value in both 64-bit halves?
    # No, vinsertf128 copies a 128-bit value. So if we have alpha in low 64 bits of xmm0,
    # the high 64 bits of that 128-bit are garbage. When we insert, we get garbage in lane 1.
    
    # So we MUST have the double in both halves of the 128-bit register, OR use a different method.
    
    # Method: use vpermilpd to replicate within 128-bit.
    # If xmm0 = [a, b] where a=alpha, b=garbage.
    # vpermilpd $0b0101, %xmm0, %xmm0 -> [a, a, b, b]? No, vpermilpd works on 64-bit elements within 128-bit.
    # vpermilpd $imm8, xmm, xmm: 
    #   imm8 bits 1:0 select source for dest element 0
    #   imm8 bits 3:2 select source for dest element 1
    #   For 128-bit: 2 elements. So only bits 1:0 matter? No, 4 elements for 256-bit, 2 for 128-bit.
    # For 128-bit with vpermilpd: 2 elements, so imm8 bits 1:0 for elem 0, bits 3:2 for elem 1.
    # vpermilpd $0b0101, %xmm0, %xmm0 -> elem0 from src[1], elem1 from src[1]. So [b, b]. Not what we want.
    # vpermilpd $0b0000, %xmm0, %xmm0 -> [a, a]. Yes!
    
    # So:
    vmovapd %xmm0, %xmm1
    vpermilpd $0b0000, %xmm1, %xmm1   # xmm1 = [alpha, alpha]
    # Now broadcast xmm1 to ymm0:
    vinsertf128 $0, %xmm1, %xmm1, %ymm0  # ymm0 low 128 = xmm1 = [alpha, alpha]
    vinsertf128 $1, %xmm1, %ymm0, %ymm0  # ymm0 high 128 = xmm1 = [alpha, alpha]
    
    # Similarly for broadcasting A[k][i], we'll do the same in the k-loop.
    
    # Vector part length (number of elements) = n & ~3
    movq    %r12, %r15
    andq    $-4, %r15         # r15 = n & ~3 (in elements)

    # i = 0
    xorl    %r9d, %r9d

.outer:
    cmpq    %r11, %r9
    jge     .done

    # Compute &B[i][0] = B_base + 8*i*n
    movq    %r12, %r8
    imulq   %r9, %r8
    salq    $3, %r8
    addq    %r14, %r8         # r8 = &B[i][0]

    # k loop: for k = i+1 to m-1
    movq    %r9, %r10
    incq    %r10              # k = i+1

    cmpq    %r11, %r10
    jge     .scale_row        # if k >= m, skip k loop

    # Initialize pointers for k = i+1
    # rax = &A[k][i] = A_base + 8*(k*m + i)
    movq    %r10, %rax
    imulq   %r11, %rax
    addq    %r9, %rax
    salq    $3, %rax
    addq    %r13, %rax        # rax = &A[k][i]

    # rbx = &B[k][0] = B_base + 8*k*n
    movq    %r10, %rbx
    imulq   %r12, %rbx
    salq    $3, %rbx
    addq    %r14, %rbx        # rbx = &B[k][0]

    .k_loop:
    # Load A[k][i] into xmm1, broadcast to all 4 double lanes in ymm1
    vmovsd  (%rax), %xmm1
    vpermilpd $0b0000, %xmm1, %xmm1   # xmm1 = [a, a] where a = A[k][i]
    vinsertf128 $0, %xmm1, %xmm1, %ymm1  # ymm1 low 128 = xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1  # ymm1 high 128 = xmm1

    # Vector part: j = 0 to r15-1, step 4
    testq   %r15, %r15
    je      .scalar_part

    movq    $0, %rcx
    .vec_loop:
    vmovupd (%rbx, %rcx, 8), %ymm2     # B[k][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2         # A[k][i] * B[k][j..j+3]
    vmovupd (%r8, %rcx, 8), %ymm3       # B[i][j..j+3]
    vaddpd  %ymm3, %ymm2, %ymm3
    vmovupd %ymm3, (%r8, %rcx, 8)
    addq    $4, %rcx
    cmpq    %r15, %rcx
    jl      .vec_loop

    .scalar_part:
    cmpq    %r15, %r12
    je      .next_k

    movq    %r15, %rcx
    .sc_loop:
    # Load A[k][i] and multiply with B[k][j], add to B[i][j]
    vmulsd  (%rax), (%rbx, %rcx, 8), %xmm1
    vaddsd  (%r8, %rcx, 8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8, %rcx, 8)
    addq    $1, %rcx
    cmpq    %r12, %rcx
    jl      .sc_loop

    .next_k:
    # Advance to next k
    lea     (%rax, %r11, 8), %rax      # rax += 8*m
    lea     (%rbx, %r12, 8), %rbx      # rbx += 8*n
    incq    %r10
    cmpq    %r11, %r10
    jl      .k_loop

    .scale_row:
    # Scale row i by alpha
    testq   %r15, %r15
    je      .sc_scale

    movq    $0, %rcx
    .vec_scale:
    vmovupd (%r8, %rcx, 8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r8, %rcx, 8)
    addq    $4, %rcx
    cmpq    %r15, %rcx
    jl      .vec_scale

    .sc_scale:
    cmpq    %r15, %r12
    je      .next_i

    movq    %r15, %rcx
    .sc_scale_loop:
    vmulsd  %xmm0, (%r8, %rcx, 8), %xmm1
    vmovsd  %xmm1, (%r8, %rcx, 8)
    addq    $1, %rcx
    cmpq    %r12, %rcx
    jl      .sc_scale_loop

    .next_i:
    incq    %r9
    jmp     .outer

.done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
.size trmm, .-trmm
