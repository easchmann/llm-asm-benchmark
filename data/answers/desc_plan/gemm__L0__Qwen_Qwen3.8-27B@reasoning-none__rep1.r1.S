    .text
    .globl gemm
    .type gemm, @function

    # Align to 16 bytes for potential performance benefits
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

    # Save callee-saved XMM registers
    # We will use %xmm6 and %xmm7 to preserve alpha and beta
    # %xmm6 for alpha, %xmm7 for beta
    # We might also need a few more for temporaries if we go beyond xmm0-5, 
    # but let's try to keep it simple.
    # Actually, we need to be careful with YMM registers used in AVX instructions.
    # If we use YMM0, it affects XMM0.
    # Let's save %xmm6 and %xmm7 to stack if we use them, or just use them and save/restore.
    # To be safe and simple, let's save %xmm6 and %xmm7 to the stack as well, 
    # or just avoid using them if possible? 
    # Wait, the ABI says xmm6-xmm15 are callee-saved. If I use them, I must save them.
    # Let's save %xmm6 and %xmm7.
    # Do I need more? 
    # I'll use %xmm0-%xmm5 for temporaries (caller-saved).
    # I'll use %xmm6 for alpha, %xmm7 for beta.
    # So I must save and restore %xmm6 and %xmm7.

    # Move alpha and beta to callee-saved xmm registers
    vmovsd %xmm0, %xmm6   # %xmm6 = alpha
    vmovsd %xmm1, %xmm7   # %xmm7 = beta

    # Save them to stack (since they are callee-saved)
    # We can push them onto the stack, but that's 16 bytes each.
    # Or we can use the stack space we reserved? No, we just pushed GPRs.
    # Let's push them.
    pushq 0   # Placeholder? No, we need to save the actual values.
    # Actually, it's easier to just push the 64-bit values.
    # But vmovapd %xmm6, (%rsp) would work if aligned?
    # Let's just use pushq for the lower 64 bits? No, that's messy.
    # Better approach: Use the stack space allocated for GPRs? No.
    # Let's just push %xmm6 and %xmm7 using a helper or manual store.
    # Since we already pushed 7 GPRs (56 bytes), the stack is likely 16-byte aligned if it was before.
    # Let's assume stack is 16-byte aligned.
    
    # Move to stack
    # We need 32 bytes for two XMMs.
    # Let's use subq $32, %rsp
    subq $32, %rsp
    vmovapd %xmm6, (%rsp)      # Save alpha
    vmovapd %xmm7, 16(%rsp)    # Save beta

    # Setup pointers and counters
    # %rdi: ni (outer loop counter)
    # %rsi: nj (constant, used for strides)
    # %rdx: nk (middle loop counter)
    # %rcx: C base pointer
    # %r8: A base pointer
    # %r9: B base pointer

    movq %rcx, %r12   # C_base
    movq %r8, %r13    # A_base
    movq %r9, %r14    # B_base

    # Precompute strides in bytes
    # C_stride = nj * 8
    # A_stride = nk * 8

    movq %rsi, %r15
    shlq $3, %r15     # %r15 = nj * 8 (stride for C and B)
    movq %rdx, %r16
    shlq $3, %r16     # %r16 = nk * 8 (stride for A)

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
cmove_scale_tail:
    cmpq $0, %rax
    jle .Lscale_done
    # Scalar multiply
    movsd (%r17), %xmm0
    mulsd %xmm7, %xmm0
    movsd %xmm0, (%r17)
    addq $8, %r17
    decq %rax
    jmp cmove_scale_tail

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
    # We can use vbroadcastsd
    vbroadcastsd %ymm3, %xmm2

    # Inner loop over j
    # C_row = C_base (%r12)
    # B_row = %rbx
    # We need to iterate j from 0 to nj-1.
    movq %rsi, %rax   # rax = nj (counter for j)
    movq %r12, %r15   # %r15 = C_row_ptr (temporary, we will restore or recompute)
    # Wait, %r15 is the stride. We cannot overwrite it permanently.
    # But we are inside the k-loop. The stride is needed after the k-loop finishes to update C_base.
    # So we must save %r15 or use a different register.
    # We have %r14 (B_base), %r13 (A_base), %r12 (C_base), %rbx (B_row), %r17 (A_row).
    # We can use %r14? No, B_base is needed? No, B_row is in %rbx. B_base is not used inside k-loop.
    # But B_base is used to initialize B_row at the start of k-loop? No, B_row is initialized once.
    # Actually, B_row is initialized to B_base at the start of the k-loop.
    # So %r14 is not needed inside the k-loop.
    # Let's use %r14 as the C_row_ptr for the inner loop.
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
cmove_inner_tail:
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
    jmp cmove_inner_tail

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
