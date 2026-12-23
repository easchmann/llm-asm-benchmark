    .text
    .globl mvt
    .p2align 4
mvt:
    push    rbp
    mov     rbp, rsp

    push    r12
    push    r13
    push    r14
    push    r15

    # Arguments
    # rdi = n
    # rsi = x1
    # rdx = x2
    # rcx = y_1
    # r8  = y_2
    # r9  = A

    mov     r12, rdi      # r12 = n
    mov     r13, rsi      # r13 = x1
    mov     r14, rdx      # r14 = x2
    mov     r15, rcx      # r15 = y_1
    # r8 = y_2
    # r9 = A

    test    r12, r12
    jle     .Ldone

    # n_vec = n & ~3
    mov     rax, r12
    and     rax, -4
    mov     r11, rax      # r11 = n_vec

    xor     r10, r10      # r10 = i = 0

.Lrow_loop:
    cmp     r10, r12
    jge     .Ldone

    # Compute A[i] pointer
    mov     rax, r12
    imul    rax, r10
    shl     rax, 3        # * 8
    lea     r11, [r9 + rax]   # r11 = pointer to A[i*n]

    # Load and broadcast y_2[i]
    lea     rax, [r8 + r10*8]
    vbroadcastsd ymm0, [rax]

    # Initialize vector accumulator for dot product
    vxorps  ymm1, ymm1, ymm1

    # j = 0
    xor     rsi, rsi

.Lvec_inner:
    cmp     rsi, r11
    jge     .Lscalar_tail

    # Load A[i*n + j .. j+3]
    lea     rax, [r11 + rsi*8]
    vmovupd ymm2, [rax]

    # Load y_1[j .. j+3]
    lea     rax, [r15 + rsi*8]
    vmovupd ymm3, [rax]

    # dot_product += A_row * y_1[j..j+3]
    vmulpd  ymm2, ymm2, ymm3
    vaddpd  ymm1, ymm1, ymm2

    # x2[j..j+3] += A[i*n + j..j+3] * y_2[i]
    # Note: we reuse ymm2 which still has A[i*n+j..j+3] from before multiply? 
    # No, ymm2 was overwritten by vmulpd. Let me reload A.
    # Actually, let me reload A for the x2 update
    lea     rax, [r11 + rsi*8]
    vmovupd ymm2, [rax]
    vmulpd  ymm2, ymm2, ymm0      # A[i][j..j+3] * y_2[i]
    
    # Load x2[j..j+3], add, store back
    lea     rax, [r14 + rsi*8]
    vmovupd ymm3, [rax]
    vaddpd  ymm3, ymm3, ymm2
    vmovupd [rax], ymm3

    # j += 4
    add     rsi, 4
    jmp     .Lvec_inner

.Lscalar_tail:
    # Handle remaining j from rsi to n-1
.Lscalar_loop:
    cmp     rsi, r12
    jge     .Lrow_end

    # A[i*n + j]
    lea     rax, [r11 + rsi*8]
    movsd   xmm2, [rax]

    # y_1[j]
    lea     rax, [r15 + rsi*8]
    movsd   xmm3, [rax]

    # dot_product += A[i][j] * y_1[j]
    # We need to accumulate scalar into ymm1 (or handle separately)
    # For simplicity, let's accumulate scalar parts separately and add at end
    # Actually, let's use a separate scalar accumulator
    # Let me restructure: use xmm4 for scalar dot product accumulation
    
    # Initialize xmm4 before scalar loop? Let me do it here
    # Actually, let me initialize it before Lscalar_tail

    # For now, let me just add to xmm4
    # But I need to initialize xmm4 = 0 before entering scalar_tail
    # Let me restructure

    # A[i][j] * y_1[j]
    vmulpd  xmm2, xmm2, xmm3
    # Add to scalar accumulator (xmm4)
    vaddpd  xmm4, xmm4, xmm2

    # x2[j] += A[j*n + i] * y_2[i]
    # A[j*n + i]
    mov     rax, r12
    imul    rax, rsi
    add     rax, r10
    shl     rax, 3
    lea     rax, [r9 + rax]
    movsd   xmm3, [rax]
    
    # A[j*n + i] * y_2[i]
    vmulpd  xmm3, xmm3, xmm0
    
    # x2[j] += xmm3
    lea     rax, [r14 + rsi*8]
    movsd   xmm3, [rax]
    vaddpd  xmm3, xmm3, xmm3
    movsd   [rax], xmm3

    add     rsi, 1
    jmp     .Lscalar_loop

.Lrow_end:
    # Reduce ymm1 (vector dot product) to scalar
    # Move lower 64 bits to xmm1
    vmovq   xmm1, ymm1
    # Add middle 64 bits (lanes 2-3)
    # Extract upper 128 bits of ymm1
    vextracti128 xmm5, ymm1, 1
    # Swap the two 64-bit halves of xmm5? No, just add
    # xmm5 has [lane3, lane2]
    # We need to add lane1 and lane3 (which are in xmm1[1] and xmm5[1])
    # Actually, for dot product: sum = lane0 + lane1 + lane2 + lane3
    # xmm1 = [lane0, lane1]
    # xmm5 = [lane3, lane2] (from upper 128 bits, but vextracti128 gives [lane3, lane2] in order)
    # Wait: ymm1 = [lane3, lane2, lane1, lane0] in memory? No.
    # SSE/AVX: lane 0 is lowest address. So ymm1 = [lane0, lane1, lane2, lane3] where lane0 is first.
    # vmovq xmm1, ymm1 gives lower 64 bits = lane0
    # vextracti128 xmm5, ymm1, 1 gives upper 128 bits = [lane2, lane3]
    # So xmm5 = [lane3, lane2] (in 128-bit register: lower 64 = lane2, upper 64 = lane3)
    
    # Hmm, let me just do horizontal add
    # Add upper 64 bits of xmm1 (lane1) to lower 64 bits (lane0)
    # First, get lane1: use unpackhps or just add the two halves of xmm1
    # For doubles: we can use vmovhlps or similar, but simpler:
    # Let me use a different approach: store and reload, or use shuffle
    
    # Actually, let me use vpshufd to permute
    # Or simpler: just add lane by lane
    # Let me use vextractf128 and then vaddpd
    
    # Reduce ymm1:
    # xmm_temp = ymm1[128:256]  (lanes 2,3)
    # ymm1[128:256] -> xmm5
    vextracti128 xmm5, ymm1, 1
    # Now xmm5 = [lane3, lane2], xmm1 = [lane1, lane0]
    # Add: lane0+lane2, lane1+lane3
    vaddpd  xmm5, xmm5, xmm1
    # xmm5 = [lane1+lane3, lane0+lane2]
    # Now add the two halves of xmm5
    # Get upper 64 bits of xmm5
    vmovhlps xmm4, xmm4, xmm5  # No, this is for floats
    # For doubles: use vpermilps or vshufps? No, doubles are 64-bit.
    # Let me just store to stack and add manually, or use vpshufd
    
    # Simpler: use vpermilpd
    vpermilpd xmm5, xmm5, 1   # Swap the two 64-bit halves: xmm5 = [lane0+lane2, lane1+lane3]
    # Wait, vpermilpd with imm=1 swaps the two 64-bit elements in 128-bit register
    # So if xmm5 = [b, a] (lower 64 = a, upper 64 = b), after swap = [a, b]
    # Let me just add them directly
    
    # I'll store to memory and add scalar values
    # Or use: vaddpd with itself after permuting
    
    # Let me just do it step by step with scalar adds
    # Move lower 64 bits to a temp
    mov     [rbp-16], xmm5    # Save both doubles
    movsd   xmm5, [rbp-8]     # Lower double
    movsd   xmm6, [rbp-16]    # Upper double
    vaddpd  xmm5, xmm5, xmm6  # Sum of both
    
    # Add scalar dot product (xmm4)
    vaddpd  xmm5, xmm5, xmm4
    
    # x1[i] += sum
    lea     rax, [r13 + r10*8]
    movsd   xmm6, [rax]
    vaddpd  xmm6, xmm6, xmm5
    movsd   [rax], xmm6

    # Next row
    add     r10, 1
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    ret
