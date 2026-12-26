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

    # Save callee-saved XMM registers we might use
    # We will use %xmm0-%xmm7 which are caller-saved, so no need to save them
    # But if we use more, we'd need to save. Let's stick to %xmm0-%xmm7 for now.
    # Actually, %xmm6 and %xmm7 are caller-saved too. All %xmm0-%xmm7 are caller-saved.
    # So no XMM saving needed if we stay within 0-7.

    # Setup pointers and counters
    # %rdi: ni (outer loop counter)
    # %rsi: nj (constant, used for strides)
    # %rdx: nk (middle loop counter)
    # %rcx: C base pointer
    # %r8: A base pointer
    # %r9: B base pointer

    # Let's copy base pointers to callee-saved registers for easier access
    movq %rcx, %r12   # C_base
    movq %r8, %r13    # A_base
    # B_base is constant, keep in %r9? No, %r9 is caller-saved, so we should preserve it if we need it.
    # Actually, we can just use %r9 directly, but if we modify it, we lose it.
    # Let's use %r14 for B_base to be safe? Or just reload?
    # Since B_base is constant, let's move it to %r14.
    movq %r9, %r14    # B_base

    # We need to preserve %rsi (nj) and %rdx (nk) and %rdi (ni).
    # %rdi will be the outer loop counter (ni).
    # %rdx will be the middle loop counter (nk).
    # %rsi is nj (constant).

    # Precompute strides in bytes
    # C_stride = nj * 8
    # A_stride = nk * 8
    # B_stride = nj * 8 (same as C_stride)

    # Let's compute C_stride = nj * 8
    # We'll use a temporary register for this. Let's use %r15 for C_stride?
    # Or compute on the fly.
    # movq %rsi, %r15
    # shlq $3, %r15   # r15 = nj * 8
    # But we need A_stride = nk * 8 too.
    # Let's use %r15 for C_stride and %r16 for A_stride.

    movq %rsi, %r15
    shlq $3, %r15     # %r15 = nj * 8 (stride for C and B)
    movq %rdx, %r16
    shlq $3, %r16     # %r16 = nk * 8 (stride for A)

    # Outer loop: i from 0 to ni-1
    # %rdi = ni
    outer_loop:
    cmpq $0, %rdi
    jle .Lend_outer

    # --- Phase 1: Scale C row by beta ---
    # C_row = C_base + i * C_stride
    # We are at the start of iteration i, so C_base already points to C[i][0]
    # Because we update C_base at the end of the previous iteration.
    # Wait, let's verify.
    # Initially, C_base = C.
    # In the first iteration (i=0), we use C_base.
    # At the end of iteration, we do C_base += C_stride.
    # So yes, C_base points to the current row.

    movq %r12, %r17   # %r17 = C_row_ptr (current position in C row)

    # Vectorized scaling: process 4 doubles at a time
    # Count = nj / 4
    # Remainder = nj % 4

    # We need to handle the vector part and the scalar part.
    # Let's compute the number of vector iterations.
    # vec_iter = nj / 4
    # rem = nj % 4

    # Instead of dividing, we can just loop while r15 (nj*8) > 0?
    # No, vector loop processes 32 bytes at a time.
    # Let's use a counter for bytes or elements.
    # Let's use %r13 as a temporary for the vector loop counter? No, %r13 is A_base.
    # Let's use %rax as a temporary counter. It's caller-saved.

    # Save nj for the remainder loop
    # We'll use %rax to count down the number of vector chunks (nj/4)
    # and handle the remainder separately.

    # Compute nj/4 and nj%4
    # We can do this with a loop or just use the fact that we can process
    # the vector part and then the scalar part.

    # Let's structure it as:
    # 1. Vector loop: while (nj >= 4)
    #    But nj is constant. We need a counter.
    # Let's move nj to %rax and decrement by 4.
    movq %rsi, %rax   # %rax = nj
    # We need to check if nj >= 4
    # If nj < 4, skip vector loop.

    # Vector loop for scaling
    vloop_scale:
    cmpq $4, %rax
    jl .Lscale_tail   # If nj < 4, go to tail
    # Load 4 doubles from C_row
    vloadedu %ymm0, (%r17)
    # Multiply by beta
    vmulpd %xmm1, %ymm0, %ymm0
    # Store back
    vstoreu %ymm0, (%r17)
    # Advance pointer
    addq $32, %r17    # 4 doubles * 8 bytes
    # Decrement counter
    subq $4, %rax
    jmp vloop_scale

.Lscale_tail:
    # Scalar tail for scaling
    # %rax contains the remainder (0 to 3)
    # Actually, if we entered vloop_scale with nj < 4, %rax = nj.
    # If we exited vloop_scale, %rax = nj % 4.
    # So we can just use %rax as the remainder count.
    # But wait, if nj was exactly a multiple of 4, %rax = 0, tail is skipped.
    # If nj was e.g. 5, we do 1 vector iter (rax becomes 1), then tail handles 1 element.
    # Correct.

    cmove_scale_tail:
    cmpq $0, %rax
    jle .Lscale_done
    # Scalar multiply
    movsd (%r17), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r17)
    addq $8, %r17
    decq %rax
    jmp cmove_scale_tail

.Lscale_done:

    # --- Phase 2: Update C row with A*B ---
    # For each k from 0 to nk-1
    # %rdx = nk (counter)
    # A_row = A_base (points to A[i][0])
    # We need to iterate k.

    # Let's set up pointers for the k-loop
    movq %r13, %r17   # %r17 = A_row_ptr (will be updated)
    # B_row_ptr needs to be computed for each k.
    # B_row = B_base + k * B_stride
    # We can keep a B_row_ptr and increment it.
    movq %r14, %r12   # Wait, %r12 is C_base. We can reuse it?
    # No, we need C_base for the next iteration.
    # Let's use a new register. We have %rbx saved.
    movq %r14, %rbx   # %rbx = B_row_ptr

    # k-loop
    k_loop:
    cmpq $0, %rdx
    jle .Lk_loop_done

    # Load A[i][k]
    movsd (%r17), %xmm0   # %xmm0 = A_val

    # Compute scale = alpha * A_val
    mulsd %xmm1, %xmm0    # Wait, %xmm1 is beta, not alpha.
    # Oops, %xmm0 was alpha, but we overwrote it with A_val.
    # We need alpha. Where is alpha?
    # It was in %xmm0 initially. We lost it!
    # We need to save alpha somewhere.
    # Let's go back and save alpha.

    # Actually, I should have saved alpha in a callee-saved register or kept it safe.
    # Let's restart the prologue part to save alpha and beta properly if needed,
    # or just reload them? No, they are arguments.
    # In System V, %xmm0 and %xmm1 are caller-saved, so the caller doesn't expect them to be preserved,
    # but the callee can destroy them. However, we need their values throughout the function.
    # So we should move them to callee-saved registers.

    # Let's fix the prologue. I'll rewrite the start.

    # (Prologue Fix)
    # We need to save alpha and beta.
    # Let's use %xmm6 and %xmm7? They are caller-saved.
    # We can move them to %xmm2 and %xmm3? Also caller-saved.
    # Actually, we can just use %xmm0 and %xmm1 throughout, as long as we don't destroy them.
    # But in the k-loop, I used %xmm0 for A_val.
    # I should use a different register for A_val.
    # Let's use %xmm2 for A_val and keep %xmm0 for alpha, %xmm1 for beta.
    # But I also used %xmm0 in the scaling loop. That's fine, I can reload or just not use %xmm0 for alpha there.
    # In scaling, I used %xmm0 for temp. That's fine.
    # In the k-loop, I need alpha and A_val.
    # Let's use %xmm2 for A_val.
    # Then compute scale = alpha * A_val in %xmm3.
    # Then broadcast %xmm3 to %ymm1? No, %ymm1 is beta.
    # Let's use %ymm2 for the broadcasted scale.
    # But I used %xmm2 for A_val. I can broadcast from %xmm2 to %ymm2? No, vbroadcastsd takes a memory operand or xmm to ymm?
    # vbroadcastsd ymm, xmm/m64
    # So I can do vbroadcastsd %ymm3, %xmm2 (if I have a form that allows xmm->ymm? No, vbroadcastsd is usually mem->ymm or xmm->ymm is vinserti128 or just move?
    # Actually, vbroadcastsd ymm, xmm works? No, the encoding is vbroadcastsd ymm, xmm/m64. So yes, I can broadcast an XMM register.
    # Wait, let's check the instruction set.
    # vbroadcastsd ymm, xmm/m64 : yes, it's a valid AVX instruction.

    # So, plan for k-loop:
    # 1. Load A_val to %xmm2.
    # 2. Compute scale = alpha * A_val in %xmm3.
    # 3. Broadcast %xmm3 to %ymm3.
    # 4. Inner loop over j.

    # Let's restart the code with this in mind.

    # (Prologue)
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r16
    pushq %r17

    movq %rcx, %r12   # C_base
    movq %r8, %r13    # A_base
    movq %r9, %r14    # B_base
    # %rsi = nj, %rdx = nk, %rdi = ni
    # %xmm0 = alpha, %xmm1 = beta

    movq %rsi, %r15
    shlq $3, %r15     # r15 = nj * 8
    movq %rdx, %r16
    shlq $3, %r16     # r16 = nk * 8

outer_loop:
    cmpq $0, %rdi
    jle .Lend_outer

    # Scale C row
    movq %r12, %r17
    movq %rsi, %rax
vloop_scale:
    cmpq $4, %rax
    jl .Lscale_tail
    vloadedu %ymm0, (%r17)
    vmulpd %xmm1, %ymm0, %ymm0
    vstoreu %ymm0, (%r17)
    addq $32, %r17
    subq $4, %rax
    jmp vloop_scale
.Lscale_tail:
cmove_scale_tail:
    cmpq $0, %rax
    jle .Lscale_done
    movsd (%r17), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r17)
    addq $8, %r17
    decq %rax
    jmp cmove_scale_tail
.Lscale_done:

    # Update C row
    movq %r13, %r17   # A_row_ptr
    movq %r14, %rbx   # B_row_ptr
k_loop:
    cmpq $0, %rdx
    jle .Lk_loop_done

    # Load A[i][k]
    movsd (%r17), %xmm2
    # Compute scale = alpha * A_val
    mulsd %xmm0, %xmm2    # %xmm2 = alpha * A_val
    # Broadcast to ymm
    vbroadcastsd %ymm3, %xmm2

    # Inner loop over j
    # C_row = C_base (%r12)
    # B_row = %rbx
    # We need to iterate j from 0 to nj-1.
    # Vectorized part first.
    movq %r12, %r15   # C_row_ptr (reuse r15? No, r15 is stride. Let's use r17? No, r17 is A_row. Let's use r12 directly and a temp pointer.)
    # Let's use %r12 as the C_row base, and %r14 as B_row base? No, %r14 is B_base.
    # Let's use %r15 for C_row_ptr? No, %r15 is stride.
    # We have %rax free? No, used in scale tail. But we are in a new scope.
    # Let's use %rax for the j-counter.
    movq %rsi, %rax   # rax = nj
    movq %r12, %r15   # r15 = C_row_ptr (temporary, we will restore or recompute)
    # Wait, %r15 is used for stride. We shouldn't overwrite it.
    # Let's use %r12 as the pointer and just increment it, then restore?
    # Or use a different register. Let's use %r17? No, that's A_row.
    # Let's use %r14? No, that's B_base.
    # We have %rbx for B_row.
    # Let's use %r13 for C_row? No, that's A_base.
    # We are running out of registers.
    # Let's reuse %r17 for C_row_ptr, since we only need A_row_ptr at the start of the k-loop.
    # But we need A_row_ptr to advance at the end of the k-loop.
    # So we can't overwrite %r17.
    # Let's use %rax for C_row_ptr? No, %rax is the counter.
    # Let's use %r14 for C_row_ptr? No, that's B_base.
    # We can save C_base in %r12 and use %r12 + offset?
    # Let's just use %r12 as the base and compute the pointer each time?
    # Or, since we are in the j-loop, we can just use %r12 and increment a separate pointer.
    # Let's use %r15 for the C_row_ptr in the j-loop, and save/restore the stride?
    # No, the stride is needed later.
    # Let's just recompute the C_row pointer from %r12 at the start of the j-loop.
    # And use %r12 as the base, and a new pointer for the current position.
    # Let's use %r14 as the C_row_ptr? No.
    # Okay, let's use %r12 as the base, and %r15 as the current pointer.
    # But %r15 is the stride. We can save it? No, it's in a register.
    # Let's just compute the pointer as %r12 + j*8? No, we are vectorizing.
    # Let's use %r12 as the base, and %rax as the counter.
    # And use %r15 as the current C pointer.
    # But we need %r15 for the stride later.
    # Let's save %r15 to the stack? No, that's slow.
    # Let's just use %r12 and %rbx as the bases, and use %r14 and %r15 as the current pointers.
    # And save the strides in %r16 and... wait, %r16 is the A stride.
    # We have %r15 (C/B stride) and %r16 (A stride).
    # If we overwrite %r15, we lose the C/B stride.
    # But we only need the C/B stride at the end of the outer loop to update C_base.
    # And we need the A stride at the end of the outer loop to update A_base.
    # So if we overwrite them in the inner loops, we lose them.
    # So we should not overwrite %r15 and %r16.
    # Let's use %r12 and %rbx as the bases, and use %r14 and %r17 as the current pointers.
    # But %r17 is A_row_ptr. We need it to advance.
    # So we can't use %r17 for C_row.
    # Let's use %r12 as the base, and %r14 as the current C pointer.
    # And %rbx as the current B pointer.
    # And we have %rax as the counter.
    # This should work.

    movq %r12, %r14   # r14 = C_row_ptr
    # %rbx is already B_row_ptr from the start of the k-loop.

    vloop_inner:
    cmpq $4, %rax
    jl .Linner_tail
    # Load 4 B values
    vloadedu %ymm0, (%rbx)
    # Load 4 C values
    vloadedu %ymm1, (%r14)
    # Multiply B by scale
    vmulpd %ymm3, %ymm0, %ymm0   # ymm0 = B * scale
    # Add to C
    vaddpd %ymm0, %ymm1, %ymm1   # ymm1 = C + B*scale
    # Store C
    vstoreu %ymm1, (%r14)
    # Advance pointers
    addq $32, %r14
    addq $32, %rbx
    # Decrement counter
    subq $4, %rax
    jmp vloop_inner

.Linner_tail:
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
    popq %r17
    popq %r16
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size gemm, .-gemm
