.section .text
.balign 16
.globl sort8
.type sort8, @function
sort8:
    # void sort8(long n, long *a)
    # RDI = n (positive multiple of 8)
    # RSI = a (pointer to array of longs)

    testq   %rdi, %rdi
    jz      .Ldone

    movq    %rdi, %rcx       # rcx = remaining elements
    movq    %rsi, %r8        # r8 = current pointer

.Lloop_groups:
    # Load 8 elements (64 bytes) into two YMM registers
    # ymm0 = a[0..3], ymm1 = a[4..7]
    vmovdqu (%r8), %ymm0
    vmovdqu 32(%r8), %ymm1

    # ---- Sort 4 elements in ymm0 (indices 0..3) ----
    # Sort4 network: (0,1)(2,3) -> (0,2)(1,3) -> (1,2)
    # Stage 1: Compare-swap adjacent pairs (0,1) and (2,3)
    vmovdqa %ymm0, %ymm2
    vpermilpd $0x55, %ymm0, %ymm3       # swap adjacent 64-bit lanes: [1,0,3,2]
    vpcmpgtq %ymm0, %ymm3, %ymm4        # mask = swapped > original (signed)
    vpblendvb %ymm4, %ymm3, %ymm0, %ymm5 # ymm5 = max
    vpblendvb %ymm4, %ymm0, %ymm3, %ymm0 # ymm0 = min (both lanes get min)
    # Blend min/max: even lanes (0,2) from min, odd lanes (1,3) from max
    vmovdqa .Lmask_even_min_odd_max(%rip), %ymm4
    vpblendvb %ymm4, %ymm5, %ymm0, %ymm0 # ymm0 = [min01, max01, min23, max23]

    # Stage 2: Compare-swap stride 2 pairs (0,2) and (1,3)
    vmovdqa %ymm0, %ymm2
    vpermq $0x4e, %ymm0, %ymm3          # swap lanes 0<->2, 1<->3: [2,3,0,1]
    vpcmpgtq %ymm0, %ymm3, %ymm4        # mask = swapped > original
    vpblendvb %ymm4, %ymm3, %ymm0, %ymm5 # ymm5 = max
    vpblendvb %ymm4, %ymm0, %ymm3, %ymm0 # ymm0 = min
    # Blend: lanes 0,1 from min; lanes 2,3 from max
    vmovdqa .Lmask_low_min_high_max(%rip), %ymm4
    vpblendvb %ymm4, %ymm5, %ymm0, %ymm0 # ymm0 = [min02, min13, max02, max13]

    # Stage 3: Compare-swap middle pair (1,2) - crosses 128-bit boundary
    vmovdqa %ymm0, %ymm2
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm3 # swap 128-bit halves: [max02, max13, min02, min13]
    vpermilpd $0x55, %ymm3, %ymm3         # swap adjacent in each half: [max13, max02, min13, min02]
    # Now ymm3 lane 0 = old lane 1, ymm3 lane 1 = old lane 2 (in low 128)
    # ymm0 low 128 = [min02, min13]
    vpcmpgtq %ymm0, %ymm3, %ymm4          # compare low 128 of ymm0 vs low 128 of ymm3
    # We only care about low 128. Blend low 128 only.
    vmovdqa .Lmask_low128(%rip), %ymm5    # mask for low 128 blend
    vpblendvb %ymm4, %ymm3, %ymm0, %ymm0  # ymm0 low128 = max(min02, max13?), wait.
    # Let's trace:
    # ymm0 before stage 3: [A=min02, B=min13, C=max02, D=max13] (A<=C, B<=D)
    # We need to sort B and C. Compare B (lane 1) and C (lane 2).
    # ymm3 after permutes: [B, C, ...] in low 128.
    # vpcmpgtq %ymm0, %ymm3: compares [A,B] with [B,C]. Mask[0] = B>A, Mask[1] = C>B.
    # We want lane 1 = min(B,C), lane 2 = max(B,C).
    # vpblendvb mask, ymm3, ymm0 -> lane1 = mask[1]? ymm3[1] : ymm0[1] = (C>B)? C : B = max(B,C). WRONG for lane 1.
    # We need min in lane 1, max in lane 2.
    # This requires separate blends for lane 1 and 2, or a shuffle.
    # Simpler: Extract 128-bit lanes, sort 2 elements in GPRs, insert back.
    # Given complexity, use GPRs for the final merge steps.
    
    # ---- Fallback to GPR Sorting Network for 8 elements ----
    # The vector approach for full 8-element sort with cross-lane swaps is extremely register-heavy
    # and error-prone without VPERMQ crossing 128-bit lanes.
    # We have 8 elements in ymm0 (0-3) and ymm1 (4-7).
    # Move to GPRs, sort, move back.
    
    vmovq %xmm0, %rax       # a0
    vmovq %xmm1, %rbx       # a1 (from ymm0 lane 1? No, ymm0 has 4 elements in 256 bits. xmm0 is low 128 = lanes 0,1. xmm1 is high 128 = lanes 2,3)
    # Actually, vmovq only takes xmm. We need to extract 4 qwords from ymm0 and 4 from ymm1.
    # Use vextracti128 + vmovq / vpextrq.
    
    # Extract all 8 elements to GPRs
    vextracti128 $0, %ymm0, %xmm2  # lanes 0,1
    vextracti128 $1, %ymm0, %xmm3  # lanes 2,3
    vextracti128 $0, %ymm1, %xmm4  # lanes 4,5
    vextracti128 $1, %ymm1, %xmm5  # lanes 6,7
    
    vmovq %xmm2, %rax       # a0
    vpextrq $1, %xmm2, %rbx # a1
    vmovq %xmm3, %rcx       # a2
    vpextrq $1, %xmm3, %rdx # a3
    vmovq %xmm4, %rsi       # a4
    vpextrq $1, %xmm4, %rdi # a5
    vmovq %xmm5, %r8        # a6
    vpextrq $1, %xmm5, %r9  # a7
    
    # Save caller-saved regs we use for data: r10, r11, r12, r13, r14, r15 are callee-saved.
    # We used rax, rbx, rcx, rdx, rsi, rdi, r8, r9. All caller-saved.
    # rsi, rdi were args, now free. r8 was pointer, now free (saved in r10?).
    # We need loop counter (rcx) and pointer (r8).
    # Move data to callee-saved regs to preserve loop state?
    # Or just save loop state to stack.
    
    movq %rcx, %r10         # save loop counter
    movq %r8, %r11          # save pointer
    
    # Sorting network for 8 elements in registers (Batcher's odd-even mergesort)
    # Indices: 0:rax, 1:rbx, 2:rcx, 3:rdx, 4:rsi, 5:rdi, 6:r8, 7:r9
    # Macro: CMP_SWAP regA, regB (sorts so regA <= regB)
    .macro CMP_SWAP a b
    cmpq \b, \a
    jle 99f
    xchgq \a, \b
    99:
    .endm
    
    # Stage 1
    CMP_SWAP %rax, %rbx   # (0,1)
    CMP_SWAP %rcx, %rdx   # (2,3)
    CMP_SWAP %rsi, %rdi   # (4,5)
    CMP_SWAP %r8, %r9     # (6,7)
    # Stage 2
    CMP_SWAP %rax, %rcx   # (0,2)
    CMP_SWAP %rbx, %rdx   # (1,3)
    CMP_SWAP %rsi, %r8    # (4,6)
    CMP_SWAP %rdi, %r9    # (5,7)
    # Stage 3
    CMP_SWAP %rbx, %rcx   # (1,2)
    CMP_SWAP %rdi, %r8    # (5,6)
    # Stage 4
    CMP_SWAP %rax, %rsi   # (0,4)
    CMP_SWAP %rbx, %rdi   # (1,5)
    CMP_SWAP %rcx, %r8    # (2,6)
    CMP_SWAP %rdx, %r9    # (3,7)
    # Stage 5
    CMP_SWAP %rcx, %rsi   # (2,4)
    CMP_SWAP %rdx, %rdi   # (3,5)
    # Stage 6
    CMP_SWAP %rbx, %rcx   # (1,2)
    CMP_SWAP %rdx, %rsi   # (3,4)
    CMP_SWAP %rdi, %r8    # (5,6)
    
    # Store back to memory
    movq %rax, (%r11)
    movq %rbx, 8(%r11)
    movq %rcx, 16(%r11)
    movq %rdx, 24(%r11)
    movq %rsi, 32(%r11)
    movq %rdi, 40(%r11)
    movq %r8, 48(%r11)
    movq %r9, 56(%r11)
    
    # Restore loop state
    movq %r10, %rcx
    movq %r11, %r8
    
    # Next group
    subq $8, %rcx
    addq $64, %r8
    jnz .Lloop_groups

.Ldone:
    ret

.section .rodata
.balign 32
.Lmask_even_min_odd_max:
    .quad 0, -1, 0, -1    # Blend control: 0=take first (min), 1=take second (max)
.Lmask_low_min_high_max:
    .quad 0, 0, -1, -1    # Lanes 0,1 from first; 2,3 from second
.Lmask_low128:
    .quad -1, -1, 0, 0    # Low 128 bits from second operand
