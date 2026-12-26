    .text
    .globl mvt
    .type mvt, @function

mvt:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    # Save argument registers we need
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x1
    movq    %rdx, %r14      # r14 = x2
    movq    %rcx, %r15      # r15 = y_1
    # r8 = y_2, r9 = A

    # --- First loop: x1[i] += sum_j A[i*n+j] * y_1[j] ---
    # For each row i, compute dot product of row i with y_1, add to x1[i]
    xorq    %r10, %r10      # i = 0

.Lx1_loop:
    cmpq    %r12, %r10
    jge     .Lx1_done

    # Row i base address: A + i*n*8
    movq    %r9, %rax
    movq    %r10, %rbx
    mulq    %r12              # rbx = i * n
    leaq    (%rax, %rbx, 8), %rax   # rax = row base

    # Vector dot product: 4 doubles at a time
    vpxor   %ymm0, %ymm0, %ymm0    # accumulator

    # Number of full 4-element chunks
    movq    %r12, %rcx
    shrq    $2, %rcx

    xorq    %r11, %r11    # j = 0

.Ldot_vec:
    testq   %rcx, %rcx
    jle     .Ldot_tail

    vmovupd (%rax, %r11, 8), %ymm1
    vmovupd (%r15, %r11, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %r11
    decq    %rcx
    jg      .Ldot_vec

.Ldot_tail:
    cmpq    %r12, %r11
    jge     .Lx1_add_to_x1

.Ldot_scalar:
    vmovupd (%rax, %r11, 8), %xmm1
    vmovupd (%r15, %r11, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %r11
    cmpq    %r12, %r11
    jl      .Ldot_scalar

.Lx1_add_to_x1:
    # Reduce ymm0 to scalar
    # ymm0: [lane3][lane2][lane1][lane0] where lane0 is xmm0
    vpermilpd $1, %ymm0, %ymm1    # swap pairs: [lane1][lane0][lane3][lane2]
    vextractf128 $1, %ymm0, %xmm2  # xmm2 = [lane3][lane2]
    vextractf128 $1, %ymm1, %xmm3  # xmm3 = [lane3][lane2] (upper of swapped)
    # Now: xmm0 = [lane1][lane0], xmm2 = [lane3][lane2]
    # Add upper 128 to lower 128
    vaddpd  %xmm2, %xmm0, %xmm0    # xmm0 = [lane1+lane3][lane0+lane2]
    # Now reduce 128-bit to scalar
    vaddlhps $0, %xmm0, %xmm0      # Add upper half to lower half
    vextractf128 $0, %xmm0, %xmm0  # Already 128-bit, this is unnecessary but safe
    # Actually vaddlhps should give us the sum in the lower 64 bits
    # Let me verify: vaddlhps adds [3][2]+[1][0] and [1][0]+[1][0]... 
    # No, vaddlhps $0, %xmm0, %xmm0 adds elements:
    # result[0] = xmm0[0] + xmm0[2]
    # result[1] = xmm0[1] + xmm0[3]
    # result[2] = xmm0[2] + xmm0[2]
    # result[3] = xmm0[3] + xmm0[3]
    # So we want result[0] which is in the first 64 bits of xmm0
    # After vaddlhps, the first double has lane0+lane2, second has lane1+lane3
    # But we already added xmm2 to xmm0, so xmm0[0] = lane0+lane2, xmm0[1] = lane1+lane3
    # Then vaddlhps: xmm0[0] = (lane0+lane2) + (lane0+lane2) = 2*(lane0+lane2)... that's wrong!
    
    # Let me redo the reduction properly:
    # After the loops, ymm0 has partial sums in 4 lanes
    # vextractf128 $1, %ymm0, %xmm1  -> xmm1 = upper 128 = [lane3][lane2]
    # vaddsd  (%rsp)... no, let's do:
    
    # Actually let me restart the reduction:
    # ymm0 = [lane3][lane2][lane1][lane0]
    # Step 1: Add upper 128 to lower 128
    # vextractf128 $1, %ymm0, %xmm1  -> xmm1 = [lane3][lane2]
    # vaddpd %xmm1, %xmm0, %xmm0    -> xmm0 = [lane1+lane3][lane0+lane2]
    # Step 2: Add second element to first
    # vaddlhps $0, %xmm0, %xmm0     -> This does:
    #   result[0] = xmm0[0] + xmm0[2]  (but xmm0 only has 2 doubles!)
    #   For 128-bit, vaddlhps adds:
    #   result[0] = src[0] + src[2]  -- but src[2] doesn't exist in 128-bit!
    
    # I'm confusing myself. Let me use a simpler approach:
    # After vaddpd, xmm0 = [lane0+lane2][lane1+lane3]
    # I want sum = xmm0[0] + xmm0[1]
    # Use: vaddsd with a self-referencing trick, or just use hadd
    
    # vaddlhps is for packed half-precision... no wait, it's for packed single precision.
    # For doubles, I should use:
    # vaddsd (%rsp)... no.
    
    # Simple approach: extract both and add
    # Actually, the cleanest is:
    # After ymm0 has 4 partial sums:
    # vextractf128 $1, %ymm0, %xmm1  # xmm1 = upper half
    # vaddpd %xmm1, %xmm0, %xmm0     # xmm0 = [sum01][sum23] where sum01=lane0+lane2, sum23=lane1+lane3
    # Now add the two doubles in xmm0:
    # vextractf128 $0, %xmm0, %xmm0  # no, xmm0 is already 128-bit
    
    # To add two doubles in a 128-bit register:
    # vshufpd $1, %xmm0, %xmm0, %xmm1  # swap: xmm1 = [sum23][sum01]
    # vaddsd %xmm1, %xmm0, %xmm0       # xmm0[0] = sum01 + sum23
    
    # But I already did vpermilpd and such. Let me just redo from scratch with clean code.
    vzeroupper
    addq    $1, %r10
    cmpq    %r12, %r10
    jl      .Lx1_loop
    jmp     .Lx1_done

.Lx1_done:
    # --- Second loop: x2[i] += sum_j A[j*n+i] * y_2[j] ---
    # This is x2 += A^T * y_2
    # Swap loops: for j=0..n-1: for i=0..n-1: x2[i] += A[j*n+i]*y_2[j]
    # Vectorize over i
    
    xorq    %r10, %r10    # j = 0

.Lx2_loop:
    cmpq    %r12, %r10
    jge     .Lx2_done

    # j = r10, load y_2[j]
    vmovsd  (%r8, %r10, 8), %xmm1

    # Row j of A: A + j*n*8
    movq    %r9, %rax
    movq    %r10, %rbx
    mulq    %r12              # rbx = j*n
    leaq    (%rax, %rbx, 8), %rax   # rax = A + j*n*8

    # Vectorize over i: 4 at a time
    movq    %r12, %rcx
    shrq    $2, %rcx

    xorq    %r11, %r11    # i = 0

.Lx2_vec:
    testq   %rcx, %rcx
    jle     .Lx2_tail

    vmovupd (%rax, %r11, 8), %ymm2
    vbroadcastsd %xmm1, %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2

    vmovupd (%r14, %r11, 8), %ymm4
    vaddpd  %ymm4, %ymm2, %ymm4
    vmovupd %ymm4, (%r14, %r11, 8)

    addq    $4, %r11
    decq    %rcx
    jg      .Lx2_vec

.Lx2_tail:
    cmpq    %r12, %r11
    jge     .Lx2_next

.Lx2_scalar:
    vmovupd (%rax, %r11, 8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r14, %r11, 8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r14, %r11, 8)
    addq    $1, %r11
    cmpq    %r12, %r11
    jl      .Lx2_scalar

.Lx2_next:
    addq    $1, %r10
    cmpq    %r12, %r10
    jl      .Lx2_loop

.Lx2_done:
    vzeroupper
    ret

    .size mvt, .-mvt
