    .text
    .globl gemm
    .type gemm, @function
    .align 16

gemm:
    # Arguments (System V AMD64 ABI):
    # %rdi: ni
    # %rsi: nj
    # %rdx: nk
    # %xmm0: alpha
    # %xmm1: beta
    # %rcx: C
    # %r8: A
    # %r9: B

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r16
    pushq %r17

    # Save callee-saved XMM registers used
    # We will use %xmm6 (ymm6) for alpha, %xmm7 (ymm7) for beta
    # Allocate space for them and save
    subq $32, %rsp
    vmovapd %xmm6, (%rsp)
    vmovapd %xmm7, 16(%rsp)

    # Move alpha and beta to callee-saved xmm registers
    # Note: Use vmovsd for scalar move, or vinserti128 later for broadcast
    vmovsd %xmm0, %xmm6   # %xmm6 = alpha
    vmovsd %xmm1, %xmm7   # %xmm7 = beta

    # Setup pointers and counters
    # %rdi: ni (outer loop counter)
    # %rsi: nj (constant, used for strides)
    # %rdx: nk (middle loop counter)
    # %rcx: C base pointer
    # %r8: A base pointer
    # %r9: B base pointer

    movq %rcx, %r12   # %r12 = C_base
    movq %r8, %r13    # %r13 = A_base
    movq %r9, %r14    # %r14 = B_base

    # Precompute strides in bytes
    # C_stride = nj * 8
    # A_stride = nk * 8
    # B_stride = nj * 8 (same as C)

    movq %rsi, %r15
    shlq $3, %r15     # %r15 = nj * 8 (stride for C and B)
    movq %rdx, %r16
    shlq $3, %r16     # %r16 = nk * 8 (stride for A)

    # Precompute vector count and remainder for nj
    # We can compute these once since nj is constant
    movq %rsi, %r17
    movq $4, %rax
    divq %rax          # %rax = nj/4, %rdx = nj%4
    # But %rdx is nk! We clobbered it.
    # We need to save nk. Let's use a different approach or save rdx.
    # Let's redo this.
    # We need nj/4 and nj%4.
    # Let's compute these in temporary registers.
    # We have %rax, %rcx available? No, %rcx is C_base (but we moved it to r12).
    # So %rcx is free now? No, C_base is in %r12. %rcx is free.
    # But we need to be careful.
    # Let's use %rcx for temporary.
    movq %rsi, %rcx
    movq $4, %rax
    divq %rax          # %rax = nj/4, %rdx = nj%4
    movq %rdx, %r17    # Save remainder in %r17? No, we need nj/4 too.
    # Let's store nj/4 and nj%4 somewhere.
    # We can recompute if needed, or store in registers.
    # Since nj is constant, we can just use %rsi and divide each time? No, too slow.
    # Let's store nj/4 in %rax? No, %rax is volatile.
    # We can store them in memory or registers.
    # We have %r15 (stride), %r16 (A stride), %r17 (free?).
    # Let's put nj/4 in %r17? But we need it for both loops.
    # Actually, we can just compute the loop bounds inside the k-loop if needed, 
    # or just use a decrementing counter.
    # The plan used a decrementing counter %rax = nj.
    # That is simpler and avoids saving nj/4.
    # So let's stick to the decrementing counter approach for the j-loop.
    # The issue was %rdx clobbered by div.
    # So we don't use div. We use decrementing %rax = %rsi (nj).
    
    outer_loop:
    cmpq $0, %rdi
    jle .Lend_outer

    # --- Phase 1: Scale C row by beta ---
    # %r12 points to C[i][0]
    movq %r12, %r17   # %r17 = C_row_ptr
    movq %rsi, %rax   # %rax = nj (counter for scaling)

    vloop_scale:
    cmpq $4, %rax
    jl .Lscale_tail
    # Load 4 doubles from C_row
    vmovupd %ymm0, (%r17)
    # Multiply by beta
    vmulpd %ymm7, %ymm0, %ymm0
    # Store back
    vmovupd %ymm0, (%r17)
    # Advance pointer
    addq $32, %r17    # 4 doubles * 8 bytes
    # Decrement counter
    subq $4, %rax
    jmp vloop_scale

    .Lscale_tail:
    # Scalar tail for scaling
    # %rax contains the remainder (0 to 3)
    .cmove_scale_tail:
    cmpq $0, %rax
    jle .Lscale_done
    # Scalar multiply
    movsd (%r17), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%r17)
    addq $8, %r17
    decq %rax
    jmp .cmove_scale_tail

    .Lscale_done:

    # --- Phase 2: Update C row with A*B ---
    # For each k from 0 to nk-1
    # %rdx = nk (counter)
    movq %r13, %r17   # %r17 = A_row_ptr
    movq %r14, %rbx   # %rbx = B_row_ptr

    k_loop:
    cmpq $0, %rdx
    jle .Lk_loop_done

    # Load A[i][k]
    movsd (%r17), %xmm2   # %xmm2 = A_val

    # Compute scale = alpha * A_val
    mulsd %xmm6, %xmm2    # %xmm2 = alpha * A_val
    
    # Broadcast to ymm for vector ops
    # Use vinserti128 to broadcast lower 64 bits to all 256 bits?
    # Or use vbroadcastsd from memory? 
    # vbroadcastsd ymm, m64 (memory operand only in some versions? No, reg is okay in AVX2? 
    # Actually, vbroadcastsd ymm, xmm is not valid. It's vbroadcastsd ymm, m64.
    # So we need to store %xmm2 to memory or use vinserti128.
    # Simpler: vinserti128 ymm, ymm, xmm, imm.
    # Or just do: vinsertf128 %ymm3, %ymm3, %xmm2, 1 ? No, that puts xmm2 in upper 128.
    # We want all 4 lanes to have the scalar.
    # Method:
    # 1. vinserti128 %ymm3, %ymm3, %xmm2, 1 -> upper 128 = xmm2, lower 128 = 0? 
    #    No, vinserti128 inserts xmm into ymm at index 0 or 1.
    #    If index 1, it replaces upper 128 bits with xmm2.
    #    But lower 128 bits are whatever ymm3 was.
    #    We need to set lower 128 bits to xmm2 as well.
    #    So:
    #    vmovdqa %ymm3, %xmm2  ? No.
    #    Better:
    #    vinserti128 %ymm3, %ymm3, %xmm2, 1  # upper = xmm2
    #    vinserti128 %ymm3, %ymm3, %xmm2, 0  # lower = xmm2 (overwrites lower, keeps upper? No, index 0 replaces lower)
    #    Wait, vinserti128 with imm=0 replaces the lower 128 bits of the destination with the source XMM.
    #    So if we do vinserti128 %ymm3, %ymm3, %xmm2, 0, it puts xmm2 in lower 128 bits.
    #    But we lost the upper 128 bits? No, the destination is read-modify-write? 
    #    No, vinserti128 dest, src1, src2, imm.
    #    dest[0:127] = src1[0:127] (if imm=0) or src2[128:255] (if imm=1)? 
    #    Actually, the instruction is:
    #    vinserti128 ymm, ymm, xmm, imm
    #    If imm=0: dest[0:127] = xmm[0:63], dest[128:255] = ymm_src[128:255]
    #    If imm=1: dest[128:255] = xmm[0:63], dest[0:127] = ymm_src[0:127]
    #    So to broadcast:
    #    vinserti128 %ymm3, %ymm3, %xmm2, 1  # upper 128 = xmm2 (only lower 64 bits of xmm2? No, xmm is 128 bits. But we only have 64 bits valid. The upper 64 bits of xmm2 are undefined/garbage?)
    #    movsd %xmm0, %xmm2 only sets lower 64 bits. The upper 64 bits of %xmm2 are unchanged.
    #    So we cannot simply use vinserti128 with %xmm2 because the upper 64 bits of %xmm2 are not zero/defined.
    #    We need to zero the upper 64 bits of %xmm2 first? 
    #    Or use a different broadcast method.
    #    
    #    Alternative: Store %xmm2 to stack, then vbroadcastsd from stack.
    #    movsd %xmm2, (%rsp)
    #    vbroadcastsd %ymm3, (%rsp)
    #    This is clean and safe.
    movsd %xmm2, (%rsp)
    vbroadcastsd %ymm3, (%rsp)

    # Inner loop over j
    # C_row = C_base (%r12)
    # B_row = %rbx
    # We need to iterate j from 0 to nj-1.
    movq %rsi, %rax   # rax = nj (counter for j)
    movq %r12, %r14   # %r14 = C_row_ptr

    vloop_inner:
    cmpq $4, %rax
    jl .Linner_tail
    # Load 4 B values
    vmovupd %ymm0, (%rbx)
    # Load 4 C values
    vmovupd %ymm1, (%r14)
    # Multiply B by scale
    vmulpd %ymm3, %ymm0, %ymm0   # ymm0 = B * scale
    # Add to C
    vaddpd %ymm0, %ymm1, %ymm1   # ymm1 = C + B*scale
    # Store C
    vmovupd %ymm1, (%r14)
    # Advance pointers
    addq $32, %r14
    addq $32, %rbx
    # Decrement counter
    subq $4, %rax
    jmp vloop_inner

    .Linner_tail:
    # Scalar tail for inner loop
    # %rax contains the remainder (0 to 3)
    .cmove_inner_tail:
    cmpq $0, %rax
    jle .Linner_done
    # Scalar update
    movsd (%rbx), %xmm0   # B_val
    mulsd %xmm2, %xmm0    # B_val * scale
    addsd (%r14), %xmm0   # C_val + B_val*scale
    movsd %xmm0, (%r14)   # Store C_val
    addq $8, %r14
    addq $8, %rbx
    decq %rax
    jmp .cmove_inner_tail

    .Linner_done:

    # End of k-loop iteration
    # Advance A_row_ptr
    addq $8, %r17
    # Advance B_row_ptr by B_stride (nj*8)
    addq %r15, %rbx   # r15 is nj*8
    # Decrement k counter
    decq %rdx
    jmp k_loop

    .Lk_loop_done:

    # End of outer loop iteration
    # Advance C_base by C_stride (nj*8)
    addq %r15, %r12
    # Advance A_base by A_stride (nk*8)
    addq %r16, %r13
    # Decrement i counter
    decq %rdi
    jmp outer_loop

    .Lend_outer:

    # Epilogue
    # Restore XMMs
    vmovapd (%rsp), %xmm6
    vmovapd 16(%rsp), %xmm7
    addq $32, %rsp

    # Restore GPRs
    popq %r17
    popq %r16
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size gemm, .-gemm
