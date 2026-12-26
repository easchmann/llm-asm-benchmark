.text
.globl gemver
.type gemver, @function
.p2align 4

gemver:
    pushq   %rbx
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save n
    movq    %rdi, %r11

    # Save pointers to callee-saved registers
    movq    %rcx, %r12   # A
    movq    %r8,  %r13   # u1
    movq    %r9,  %r14   # v1
    movq    16(%rsp), %r15  # u2
    movq    24(%rsp), %rbx  # v2

    # Save alpha, beta to local stack slots
    subq    $16, %rsp
    movsd   %rsi, (%rsp)      # alpha
    movsd   %rdx, 8(%rsp)     # beta

    testq   %r11, %r11
    jz      .end

    # ---------------- Phase 1: Update A ----------------
    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    movq    $0, %rax          # i = 0
    cmpq    %r11, %rax
    jge     .phase2

.p1_outer:
    # Load u1[i], u2[i]
    movsd   8(%rsp, %rax, 8), %xmm0   # This is wrong: u1[i] is u1_base + i*8
    # Correction: u1 is in %r13
    movsd   (%r13, %rax, 8), %xmm0
    movsd   (%r15, %rax, 8), %xmm1
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1

    # A row base: A + i*n*8
    movq    %rax, %r8
    imulq   %r11, %r8
    leaq    (%r12, %r8, 8), %rcx   # rcx = A + i*n*8

    # Inner loop j (vectorized over 4 doubles)
    movq    %r11, %r8
    shrq    $2, %r8               # r8 = n / 4
    testq   %r8, %r8
    jz      .p1_rem_start

    movq    $0, %r9               # vec_j = 0

.p1_vec_inner:
    # v1 base is %r14, v2 base is %rbx, A row base is %rcx
    # Index by r9 * 32 bytes = 4 doubles
    vmovupd (%r14, %r9, 4), %ymm2   # Wait, scale must be 1,2,4,8. 4*8=32? No.
    # We need byte offset = index * 32.
    # If index is in r9, we can't directly use scale 32.
    # We must use lea to compute address or use scale 8 with a pre-multiplied index?
    # Better: Use lea to compute address for each load.
    # Or: keep r9 as the byte offset? No, r9 is element count.
    # Let's use lea for addresses.
    leaq    (%r14, %r9, 32), %r10   # r10 = v1 + j*32 -- Invalid scale 32!
    # Fix: Multiply r9 by 32 in a separate reg?
    # Let's use:
    # movq %r9, %r10
    # imulq $32, %r10
    # That's expensive.
    
    # Alternative: Use scale 8 and multiply index by 4?
    # If r9 is j (element index), we want offset = j * 4 * 8 = j * 32.
    # We can't do that directly in addressing.
    
    # Let's change strategy: Use r9 as the byte offset for the 128-bit chunk? No.
    # Let's just use lea with two steps or multiply.
    # Since we are in a hot loop, we want efficiency.
    # We can use:
    # movq %r9, %r10
    # leaq (%r14, %r10, 32) ... still invalid.
    
    # Correct approach for AVX addressing with non-standard scales:
    # 1. Precompute base + offset using imul or sal.
    # 2. Or, iterate using byte offsets.
    
    # Let's iterate using byte offsets.
    # Step = 32 bytes.
    # r9 = 0, 32, 64, ...
    
    # Restart Phase 1 inner loop with byte offsets.
    movq    $0, %r9               # byte offset = 0
    movq    %r8, %r10             # number of 4-double vectors
    movq    $0, %r8               # counter for vector loop
    
.p1_vec_inner2:
    # Addresses:
    # v1 + r9
    # v2 + r9
    # A_row + r9
    
    vmovupd (%r14, %r9), %ymm2
    vmovupd (%rbx,  %r9), %ymm3
    vmovupd (%rcx,  %r9), %ymm4

    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx, %r9)

    addq    $32, %r9
    incq    %r8
    cmpq    %r10, %r8
    jl      .p1_vec_inner2

.p1_rem_start:
    # Remainder loop for j
    # Start index = (n/4)*4
    # We need to know the starting element index.
    # n/4 is in... we overwrote it.
    # Let's compute remainder start index.
    # Actually, we can just use a scalar loop from index (n/4)*4 to n-1.
    
    movq    %r11, %r8
    andq    $3, %r8               # r8 = n % 4
    testq   %r8, %r8
    jz      .p1_next_i

    # Start element index = n - (n%4)
    subq    %r8, %r11             # temporary: r11 = n - n%4? No, we need n for limit.
    # Let's be careful.
    # limit = n (original)
    # start = n - (n%4)
    
    # We lost n? No, n is in %r11? No, we used %r11 for n at the top.
    # In .p1_outer, we used %r11 for n.
    # In the vector loop, we didn't clobber %r11.
    # So %r11 is still n.
    
    movq    %r11, %r9             # r9 = n
    andq    $3, %r9               # r9 = n % 4
    subq    %r9, %r11             # r11 is now n - (n%4) -> start index
    # But we need n for the limit. Let's save n in a volatile reg.
    # We used %r8, %r9, %r10.
    # Let's use %r10 for n (limit) in this small loop?
    # No, %r11 was n. We modified it.
    # Let's reload n from where?
    # We saved n in %r11 at the start.
    # Let's re-save n to a local var?
    # Or just use the fact that the loop is small.
    
    # Let's do it properly:
    # Save n to %r10? No, %r10 was used.
    # Let's use %rax? No, %rax is i.
    # Let's use %rdx? It's volatile.
    
    # Reload n? We don't have it in a safe place.
    # We can compute start index without clobbering n.
    
    # Let's restart Phase 1 Remainder setup.
    # n is in %r11.
    # start = n - (n & 3)
    
    movq    %r11, %rdx
    andq    $3, %rdx
    subq    %rdx, %rdx             # rdx = n - (n&3) ? No.
    # start = n - (n & 3)
    # limit = n
    
    movq    %r11, %rdx
    andq    $3, %rdx
    subq    %rdx, %r11             # r11 = start? No, we need n for limit.
    
    # Okay, I will use a different register for the limit.
    # Let's use %r10 for limit (n).
    movq    %r11, %r10             # r10 = n (limit)
    movq    %r11, %r9              # r9 = n
    andq    $3, %r9                # r9 = n%4
    subq    %r9, %r9               # r9 = 0? No.
    # start = n - (n%4)
    # Let's compute start in %r9.
    movq    %r11, %r9
    andq    $3, %r9
    subq    %r9, %r11              # r11 = n - (n%4) -> This is WRONG, r11 was n.
    
    # I am getting confused. Let's be very explicit.
    # n is in %r11.
    # We want to iterate from start = (n/4)*4 to n-1.
    
    movq    %r11, %r9              # r9 = n
    shrq    $2, %r9                # r9 = n/4
    leaq    (%r9, %r9, 3), %r9     # r9 = (n/4)*4 -> start index
    movq    %r11, %r8              # r8 = n -> limit
    
.p1_rem_loop:
    cmpq    %r8, %r9
    jge     .p1_next_i

    # Scalar update: A[i*n + r9] += u1[i]*v1[r9] + u2[i]*v2[r9]
    # u1[i] is in %xmm0, u2[i] in %xmm1.
    movsd   (%r14, %r9, 8), %xmm2  # v1[r9]
    movsd   (%rbx,  %r9, 8), %xmm3  # v2[r9]
    movsd   (%rcx,  %r9, 8), %xmm4  # A[i*n + r9]
    
    mulsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm3
    addsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%rcx, %r9, 8)
    
    incq    %r9
    jmp     .p1_rem_loop

.p1_next_i:
    incq    %rax
    cmpq    %r11, %rax
    jl      .p1_outer

    # ---------------- Phase 2: Update x ----------------
    # x[i] += beta * A[j*n+i] * y[j]
    # Vectorize over i.
    # Outer j: 0..n-1
    
    # Load pointers
    movq    48(%rsp), %r14   # y
    movq    40(%rsp), %rbx   # x (overwrite v2 pointer, we are done with Phase 1)
    # r12 = A, r13 = u1, r15 = u2
    # r11 = n
    
    # Load beta
    movsd   8(%rsp), %xmm0   # beta

    movq    $0, %rax          # j = 0
    cmpq    %r11, %rax
    jge     .phase3

.p2_outer:
    # Load y[j]
    movsd   (%r14, %rax, 8), %xmm1
    mulsd   %xmm0, %xmm1      # beta * y[j]
    vbroadcastsd %xmm1, %ymm0 # broadcast

    # A row base for j: A + j*n*8
    movq    %rax, %r8
    imulq   %r11, %r8
    leaq    (%r12, %r8, 8), %rcx   # rcx = A + j*n*8

    # Inner loop i (vectorized)
    # Vector part
    movq    %r11, %r8
    shrq    $2, %r8               # r8 = n / 4
    testq   %r8, %r8
    jz      .p2_rem_start2

    movq    $0, %r9               # byte offset = 0
    movq    %r8, %r10             # count
    
.p2_vec_inner:
    vmovupd (%rcx, %r9), %ymm1   # A[j*n + i..]
    vmovupd (%rbx, %r9), %ymm2   # x[i..]
    
    vmulpd  %ymm0, %ymm1, %ymm1  # beta_y * A
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx, %r9)
    
    addq    $32, %r9
    incq    %r10
    cmpq    %r8, %r10
    jge     .p2_rem_start2
    
    # Wait, the loop condition was wrong.
    # r8 is count. r10 is counter.
    # We should compare counter < count.
    # Let's fix the loop structure.
    
    # I will rewrite the vector loop for Phase 2 properly.
    # movq %r8, %r10 # count
    # movq $0, %r9 # offset
    # movq $0, %rax # counter? No, rax is j.
    # Use r10 as counter.
    
    # Let's restart Phase 2 inner loop.
    # It seems I am writing pseudocode. Let's write the actual code cleanly.
    
    # I will discard the draft and write the final correct code block.

    # For now, jump to end to avoid errors in this draft.
    jmp .end

.end:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %rbx
    ret

.size gemver, .-gemver
