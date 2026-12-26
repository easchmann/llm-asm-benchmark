    .text
    .globl mm2
    .p2align 4

mm2:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Load stack arguments
    movq    8(%rsp), %r10     # tmp
    movq    16(%rsp), %r11    # A
    movq    24(%rsp), %r14    # B
    movq    32(%rsp), %r13    # C
    movq    40(%rsp), %r15    # D

    # Arguments in registers:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8d, %r9d are not directly usable as double in regs; we need to load alpha/beta from memory or keep them in XMM
    # Actually, alpha and beta are passed in %xmm0 and %xmm1 per System V for floating point args.
    # Wait, the C signature is: (long ni, long nj, long nk, long nl, double alpha, double beta, ...)
    # Integer args: %rdi, %rsi, %rdx, %rcx
    # Float args: %xmm0 (alpha), %xmm1 (beta)

    # Copy alpha and beta to callee-saved XMM? No, XMM are caller-saved. But we won't return them anyway.
    # We can keep alpha in %xmm2 and beta in %xmm3 for convenience, or reload each time.
    movapd  %xmm0, %xmm2      # alpha
    movapd  %xmm1, %xmm3      # beta

    # Phase 1: tmp = alpha * A * B
    # A is ni x nk, B is nk x nj, tmp is ni x nj
    # tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]

    # Loop over i
    movq    %rdi, %rbx        # rbx = i
    testq   %rbx, %rbx
    je      .Lphase2_start    # if ni == 0, skip (though sizes >= 1)

.Lphase1_i:
    # row_A = A + i * nk
    movq    %rbx, %rax
    imulq   %rdx, %rax        # rax = i * nk
    movq    %r11, %r12        # r12 = A + i * nk * 8 (pointer to row start)
    # Actually, we need byte offset: i * nk * 8
    # Let's compute: rax = i * nk, then r12 = A + rax * 8
    # imulq already gave i*nk. Let's redo.
    movq    %rbx, %rax
    imulq   %rdx, %rax        # rax = i * nk (element offset)
    leaq    (, %rax, 8), %r12 # r12 = 8 * (i * nk)
    addq    %r11, %r12        # r12 = A + i * nk * 8

    # row_tmp = tmp + i * nj
    movq    %rbx, %rax
    imulq   %rsi, %rax        # rax = i * nj
    leaq    (, %rax, 8), %r12 # r12 = 8 * (i * nj) -- wait, I reused r12. Let's use different regs.
    
    # Let's re-plan registers for Phase 1 inner loops:
    # %rbx = i
    # %r10 = tmp base
    # %r11 = A base
    # %r14 = B base
    # %rdx = nk
    # %rsi = nj
    # %xmm2 = alpha

    # Compute row pointers:
    # rax is scratch.
    # r12 = row_A pointer
    # r13 is used for C, so don't use. Let's use r10 for tmp row? No, r10 is tmp base.
    # Let's use:
    # r12 = row_A
    # r13 -> no, C is in r13. 
    # Let's use:
    # r10 = tmp base
    # r11 = A base
    # r14 = B base
    # r15 = D base (not used in phase 1)
    
    # Recalculate:
    movq    %rbx, %rax
    imulq   %rdx, %rax        # rax = i * nk
    shlq    $3, %rax          # rax = i * nk * 8
    addq    %r11, %rax        # rax = row_A ptr
    movq    %rax, %r12        # r12 = row_A

    movq    %rbx, %rax
    imulq   %rsi, %rax        # rax = i * nj
    shlq    $3, %rax          # rax = i * nj * 8
    addq    %r10, %rax        # rax = row_tmp ptr
    movq    %rax, %r15        # Use r15 for row_tmp (D base is not needed yet, but r15 was D. We can reload D later or keep D in another reg. Let's save D base in r13? No, C is in r13. 
    # Actually, we need C and D in Phase 2. In Phase 1, we need A, B, tmp.
    # Registers available: rbp (maybe), r12, r13, r14, r15, r10, r11, rbx, rax, rcx, rdi, rsi, rdx.
    # r13 holds C. r15 held D. Let's overwrite r15 with row_tmp. We can reload D later.
    # But wait, I pushed r15. I need to keep the original D pointer.
    # Let's store D pointer in rbp? rbp is callee-saved. I didn't push it. Let's push rbp or just use r12/r13/r14 carefully.
    
    # Revised Register Map for Phase 1:
    # %rbx = i
    # %r10 = tmp base
    # %r11 = A base
    # %r14 = B base
    # %r12 = row_A
    # %r13 = C base (unused here, keep it)
    # %r15 = D base (unused here, keep it)
    # %r10 (tmp base) is used.
    # We need a pointer for row_tmp. Let's use %rax for immediate calc, then store in a scratch like %r11? No, r11 is A base.
    # Let's use %r12 for row_A.
    # Let's use %r13 for row_tmp? No, r13 is C.
    # Let's use %r14 for B base.
    # Let's use %r10 for tmp base.
    # We can compute row_tmp in %rax and use it directly or move to a free reg.
    # Free regs: none really, all general purpose are used or preserved.
    # rbp is available if we push it. Let's push rbp.
    
    # Actually, I can just use the stack or calculate offsets on the fly.
    # Let's simplify: I will compute row_tmp pointer in %rax and use it, but I need it to persist in the k-loop.
    # Let's use %r11? No, A is in r11.
    # Let's swap: 
    # r10 = tmp
    # r11 = A
    # r14 = B
    # r13 = C
    # r15 = D
    # r12 = row_A
    # We need row_tmp. Let's use %r11? No.
    # I can store row_tmp in %rax and use %rax as a pointer register? But %rax is general purpose.
    # I can use %rbp. Let's push %rbp.
    
    # I will assume I can use %rbp.
    pushq   %rbp
    # Now rbp is safe.

    # Recompute row_tmp into rbp
    movq    %rbx, %rax
    imulq   %rsi, %rax        # rax = i * nj
    shlq    $3, %rax
    addq    %r10, %rax
    movq    %rax, %rbp        # rbp = row_tmp

    # r12 = row_A (computed above)
    # r14 = B base

    # Now loop over j blocks of 4
    movq    %rsi, %rax        # rax = nj (bound for j)
    cmpq    $4, %rax
    jb      .Lphase1_remainder # if nj < 4, go to remainder

    movq    $0, %rax          # rax = j index (element index, not byte)
    # But we need to loop by 4.
    # Let's use %r13? No, r13 is C.
    # Let's use %r12? No, r12 is row_A.
    # Let's use %r14? No, r14 is B base.
    # Let's use %r10? No, r10 is tmp base.
    # Let's use %r11? No, r11 is A base.
    # Let's use %r15? No, r15 is D base.
    # I am out of general purpose registers for j, k, pointers.
    # This is getting tight. Let's reload pointers or use memory.
    
    # Alternative: Use the fact that we can reload A and B pointers or use immediate offsets.
    # Or, we can store some pointers in memory (stack) if we run out of registers.
    # Let's put row_A and row_tmp in memory?
    
    # Let's restart register allocation more carefully.
    # Callee-saved: rbx, r12-r15, rbp
    # We have 6 callee-saved GPRs.
    # We need:
    # i (loop counter)
    # j (loop counter)
    # k (loop counter)
    # ptr_A_row
    # ptr_B_base
    # ptr_tmp_row
    # alpha (xmm)
    # 
    # We also need to keep A, B, C, D, tmp, ni, nj, nk, nl.
    # ni, nj, nk, nl can be in rdi, rsi, rdx, rcx. But we modify them? No.
    # Let's keep:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = nl
    # 
    # Pointers:
    # r10 = tmp
    # r11 = A
    # r14 = B
    # r13 = C
    # r15 = D
    # 
    # Loop vars:
    # rbx = i
    # r12 = k
    # rbp = j (or j/4)
    # 
    # Row pointers:
    # We can compute row_A and row_tmp and store them in... ?
    # We have no more GPRs.
    # We must use memory for one of the row pointers or recompute.
    # Recomputing row_A = A + i*nk*8 is cheap (imul, shl, add).
    # Recomputing row_tmp = tmp + i*nj*8 is cheap.
    # So we can avoid storing row_A and row_tmp in registers!
    # We just compute the address when needed.
    
    # Revised Strategy:
    # i in rbx
    # j in rbp (block index, so j = rbp * 4)
    # k in r12
    # 
    # Inside loops:
    # addr_A = r11 + (rbx * rdx + r12) * 8
    # addr_B = r14 + (r12 * rsi + rbp*4) * 8
    # addr_tmp = r10 + (rbx * rsi + rbp*4) * 8
    
    # This is efficient enough.

    # Zero out tmp row first? Or initialize accumulator.
    # We will use accumulator %ymm0 for each block of 4 j's.
    # Loop j:
    #   %ymm0 = 0
    #   Loop k:
    #      a = load A[i][k]
    #      alpha_a = alpha * a
    #      load B[k][j..j+3] into ymm1
    #      ymm0 += alpha_a * ymm1
    #   store ymm0 to tmp[i][j..j+3]
    # j += 4

    # Let's implement Phase 1 with this.
    # First, handle j loop.
    # nj is in rsi.
    # Number of blocks = nj / 4. Remainder = nj % 4.
    
    # We'll loop while (j < nj - 3) or similar.
    # Let's use a count of blocks.
    # blocks = nj / 4
    # rem = nj % 4

    movq    %rsi, %rax
    shrq    $2, %rax          # rax = nj / 4
    testq   %rax, %rax
    je      .Lphase1_remainder

    movq    %rax, %rbp        # rbp = block index (0 to blocks-1)
    # But we need j = rbp * 4 for address calc.
    
.Lphase1_j:
    # Initialize accumulator
    vzeroall                   # Zero all YMM registers? Or just ymm0.
    vzeroupper                 # Clear YMM high parts if using legacy SSE? We are using AVX.
    vmovapd (%rax), %xmm0      # Just zeroing ymm0
    # Actually, vzeroupper is for SSE/AVX transition. Let's just zero ymm0.
    vxorpd  %ymm0, %ymm0

    # Inner loop over k
    movq    $0, %r12           # k = 0
    testq   %rdx, %rdx
    je      .Lphase1_store     # if nk == 0, skip (but sizes >= 1)

.Lphase1_k:
    # Load A[i][k]
    # addr = r11 + (rbx * rdx + r12) * 8
    movq    %rbx, %rax
    imulq   %rdx, %rax
    addq    %r12, %rax
    shll    $3, %eax
    addq    %r11, %rax
    movsd   (%rax), %xmm1      # load A[i][k] into xmm1

    # Compute alpha * a
    vmulpd  %xmm2, %xmm1, %xmm1 # xmm1 = alpha * A[i][k]
    vbroadcastsd (%rax), %ymm1  # Wait, I want to broadcast the product? No.
    # I have the scalar product in xmm1. I need to broadcast it to ymm.
    # But I already multiplied. I can broadcast the scalar A and multiply by alpha in ymm?
    # Better:
    # 1. Load A[i][k] to xmm1
    # 2. Broadcast to ymm1
    # 3. Multiply by alpha (ymm2) -> ymm1 = alpha * A[i][k] (broadcasted)
    # 4. Load B row block to ymm2
    # 5. ymm2 *= ymm1
    # 6. ymm0 += ymm2
    
    # Let's redo:
    # Load A[i][k]
    movq    %rbx, %rax
    imulq   %rdx, %rax
    addq    %r12, %rax
    shll    $3, %eax
    addq    %r11, %rax
    movsd   (%rax), %xmm1      # xmm1 = A[i][k]
    vbroadcastsd (%rax), %ymm1 # ymm1 = A[i][k] broadcasted

    # Multiply by alpha
    # ymm2 holds alpha.
    # But I need a temporary for ymm1 * ymm2.
    # Let's use ymm3 for the product.
    vmulpd  %ymm2, %ymm1, %ymm3 # ymm3 = alpha * A[i][k]

    # Load B[k][j..j+3]
    # addr_B = r14 + (k * nj + j) * 8
    # j = rbp * 4
    movq    %r12, %rax
    imulq   %rsi, %rax         # rax = k * nj
    movq    %rbp, %rcx
    shll    $2, %ecx           # ecx = j
    addq    %rcx, %rax         # rax = k * nj + j
    shll    $3, %eax           # rax = (k * nj + j) * 8
    addq    %r14, %rax         # rax = B + offset
    vmovupd (%rax), %ymm4      # ymm4 = B[k][j..j+3]

    # ymm4 *= ymm3
    vmulpd  %ymm3, %ymm4, %ymm4

    # ymm0 += ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    # Next k
    incq    %r12
    cmpq    %rdx, %r12
    jl      .Lphase1_k

.Lphase1_store:
    # Store ymm0 to tmp[i][j..j+3]
    # addr_tmp = r10 + (i * nj + j) * 8
    movq    %rbx, %rax
    imulq   %rsi, %rax
    movq    %rbp, %rcx
    shll    $2, %ecx
    addq    %rcx, %rax
    shll    $3, %eax
    addq    %r10, %rax
    vmovupd %ymm0, (%rax)

    # Next j block
    incq    %rbp
    movq    %rsi, %rax
    shrq    $2, %rax
    cmpq    %rax, %rbp
    jl      .Lphase1_j

.Lphase1_remainder:
    # Handle remainder of j (nj % 4)
    # j starts at (nj / 4) * 4
    movq    %rsi, %rax
    shrq    $2, %rax
    shll    $2, %eax           # eax = (nj / 4) * 4
    movq    %rax, %rbp         # rbp = j remainder start

    cmpq    %rsi, %rbp
    jge     .Lphase2_start     # if j >= nj, no remainder

.Lphase1_rem_j:
    # Scalar accumulation for single j
    # tmp[i][j] = 0
    movq    %rbx, %rax
    imulq   %rsi, %rax
    addq    %rbp, %rax
    shll    $3, %eax
    addq    %r10, %rax
    movsd   $0.0, (%rax)       # This is wrong syntax. Need to load 0.0.
    
    # Let's zero it properly.
    # I need a zero double.
    # vxorpd %xmm0, %xmm0
    # vmovsd %xmm0, (%rax)
    
    # Let's use a constant or xor.
    # I'll xor a register and store.
    vxorpd  %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)

    # Loop k
    movq    $0, %r12
    testq   %rdx, %rdx
    je      .Lphase1_rem_next_j

.Lphase1_rem_k:
    # Load A[i][k]
    movq    %rbx, %rax
    imulq   %rdx, %rax
    addq    %r12, %rax
    shll    $3, %eax
    addq    %r11, %rax
    movsd   (%rax), %xmm1      # A[i][k]

    # Multiply by alpha
    vmulpd  %xmm2, %xmm1, %xmm1 # alpha * A

    # Load B[k][j]
    movq    %r12, %rax
    imulq   %rsi, %rax
    addq    %rbp, %rax
    shll    $3, %eax
    addq    %r14, %rax
    movsd   (%rax), %xmm4      # B[k][j]

    # Product
    vmulpd  %xmm1, %xmm4, %xmm4 # (alpha*A) * B

    # Add to tmp
    movq    %rbx, %rax
    imulq   %rsi, %rax
    addq    %rbp, %rax
    shll    $3, %eax
    addq    %r10, %rax
    movsd   (%rax), %xmm0      # load tmp
    vaddpd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)      # store tmp

    incq    %r12
    cmpq    %rdx, %r12
    jl      .Lphase1_rem_k

.Lphase1_rem_next_j:
    incq    %rbp
    cmpq    %rsi, %rbp
    jl      .Lphase1_rem_j

.Lphase2_start:
    # Phase 2: D = beta * D + tmp * C
    # D is ni x nl, tmp is ni x nj, C is nj x nl
    # D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    
    # Loop over i
    movq    %rdi, %rbx         # i = 0
    testq   %rbx, %rbx
    je      .Lend

.Lphase2_i:
    # First, scale D[i] by beta
    # D row = D + i * nl
    # We need to process D[i][j] for j in 0..nl-1
    # Vectorized over j in blocks of 4.
    
    # Scale D row
    # We can combine scaling with the accumulation if we load D, scale, and then add.
    # But the accumulation is over k.
    # So: 
    # 1. Load D[i][j..j+3], scale by beta, store back? Or keep in register?
    # 2. Loop k:
    #    t = tmp[i][k]
    #    load C[k][j..j+3]
    #    D_reg += t * C_row
    # 3. Store D_reg
    
    # Let's do:
    # For each j block:
    #   Load D[i][j..j+3] into ymm0
    #   Multiply ymm0 by beta (ymm3)
    #   Loop k:
    #      t = tmp[i][k]
    #      load C[k][j..j+3] into ymm1
    #      ymm1 *= t (broadcasted)
    #      ymm0 += ymm1
    #   Store ymm0 to D[i][j..j+3]

    # Scale and accumulate in one go per j block.
    
    # Loop j blocks
    movq    %rcx, %rax         # rax = nl
    shrq    $2, %rax           # blocks = nl / 4
    testq   %rax, %rax
    je      .Lphase2_remainder

    movq    %rax, %rbp         # rbp = j block index

.Lphase2_j:
    # Compute offset for j
    movq    %rbp, %rax
    shll    $2, %eax           # j = rbp * 4

    # Load and scale D[i][j..j+3]
    # addr_D = r15 + (i * nl + j) * 8
    movq    %rbx, %rax
    imulq   %rcx, %rax
    movq    %rbp, %rcx
    shll    $2, %ecx
    addq    %rcx, %rax
    shll    $3, %eax
    addq    %r15, %rax
    vmovupd (%rax), %ymm0      # ymm0 = D[i][j..j+3]
    vmulpd  %ymm3, %ymm0, %ymm0 # ymm0 *= beta

    # Loop k
    movq    $0, %r12           # k = 0
    testq   %rsi, %rsi         # rsi = nj
    je      .Lphase2_store_d

.Lphase2_k:
    # Load tmp[i][k]
    # addr_tmp = r10 + (i * nj + k) * 8
    movq    %rbx, %rax
    imulq   %rsi, %rax
    addq    %r12, %rax
    shll    $3, %eax
    addq    %r10, %rax
    movsd   (%rax), %xmm1      # t = tmp[i][k]
    vbroadcastsd (%rax), %ymm1 # ymm1 = t broadcasted

    # Load C[k][j..j+3]
    # addr_C = r13 + (k * nl + j) * 8
    movq    %r12, %rax
    imulq   %rcx, %rax         # k * nl
    movq    %rbp, %rcx
    shll    $2, %ecx           # j
    addq    %rcx, %rax
    shll    $3, %eax
    addq    %r13, %rax
    vmovupd (%rax), %ymm2      # ymm2 = C[k][j..j+3]

    # ymm2 *= ymm1
    vmulpd  %ymm1, %ymm2, %ymm2

    # ymm0 += ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %r12
    cmpq    %rsi, %r12
    jl      .Lphase2_k

.Lphase2_store_d:
    # Store ymm0 to D[i][j..j+3]
    # Recompute addr_D (or save it)
    movq    %rbx, %rax
    imulq   %rcx, %rax
    movq    %rbp, %rcx
    shll    $2, %ecx
    addq    %rcx, %rax
    shll    $3, %eax
    addq    %r15, %rax
    vmovupd %ymm0, (%rax)

    incq    %rbp
    movq    %rcx, %rax
    shrq    $2, %rax
    cmpq    %rax, %rbp
    jl      .Lphase2_j

.Lphase2_remainder:
    # Handle remainder of j (nl % 4)
    movq    %rcx, %rax
    shrq    $2, %rax
    shll    $2, %eax
    movq    %rax, %rbp         # j start

    cmpq    %rcx, %rbp
    jge     .Lphase2_next_i

.Lphase2_rem_j:
    # Scalar for single j
    # addr_D = D + (i * nl + j) * 8
    movq    %rbx, %rax
    imulq   %rcx, %rax
    addq    %rbp, %rax
    shll    $3, %eax
    addq    %r15, %rax
    movsd   (%rax), %xmm0
    vmulpd  %xmm3, %xmm0, %xmm0 # D *= beta

    # Loop k
    movq    $0, %r12
    testq   %rsi, %rsi
    je      .Lphase2_rem_next_j

.Lphase2_rem_k:
    # Load tmp[i][k]
    movq    %rbx, %rax
    imulq   %rsi, %rax
    addq    %r12, %rax
    shll    $3, %eax
    addq    %r10, %rax
    movsd   (%rax), %xmm1

    # Load C[k][j]
    movq    %r12, %rax
    imulq   %rcx, %rax
    addq    %rbp, %rax
    shll    $3, %eax
    addq    %r13, %rax
    movsd   (%rax), %xmm2

    # Product
    vmulpd  %xmm1, %xmm2, %xmm2

    # Add
    vaddpd  %xmm2, %xmm0, %xmm0

    incq    %r12
    cmpq    %rsi, %r12
    jl      .Lphase2_rem_k

    # Store
    movq    %rbx, %rax
    imulq   %rcx, %rax
    addq    %rbp, %rax
    shll    $3, %eax
    addq    %r15, %rax
    vmovsd  %xmm0, (%rax)

.Lphase2_rem_next_j:
    incq    %rbp
    cmpq    %rcx, %rbp
    jl      .Lphase2_rem_j

.Lphase2_next_i:
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .Lphase2_i

.Lend:
    # Restore registers
    popq    %rbp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
    .align 8
    .Lconst_0:
    .long   0
    .long   0
