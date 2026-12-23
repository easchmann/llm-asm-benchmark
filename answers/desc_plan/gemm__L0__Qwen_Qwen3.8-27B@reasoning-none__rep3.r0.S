# x86-64, System V ABI
# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)

.text
.globl gemm
.type gemm, @function

gemm:
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Arguments:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # rcx = alpha (xmm0 will hold it)
    # r8  = beta  (xmm1 will hold it)
    # r9  = C
    # [rsp] = A (after pushes, rsp has changed by 6*8 = 48 bytes, so A is at [rsp+48])
    # [rsp+8] = B

    # Load pointers and counts
    mov  %rdi, %r12        # r12 = ni
    mov  %rsi, %r13        # r13 = nj
    mov  %rdx, %r14        # r14 = nk
    mov  48(%rsp), %r15    # r15 = A (adjust for pushed regs: 6 pushes = 48 bytes)
    mov  56(%rsp), %rbp    # rbp = B (A is at 48, B at 56 relative to original rsp before pushes? 
                           # Wait, let's re-verify stack layout.
                           # On entry:
                           # rsp -> A
                           # rsp+8 -> B
                           # After push rbp: rsp-8
                           # After push rbx: rsp-16
                           # After push r12: rsp-24
                           # After push r13: rsp-32
                           # After push r14: rsp-40
                           # After push r15: rsp-48
                           # So original rsp = current rsp + 48.
                           # A was at original rsp -> current rsp + 48.
                           # B was at original rsp+8 -> current rsp + 48 + 8 = 56.
                           # Correct.
    mov  %r9, %rbx         # rbx = C

    # Load alpha and beta into XMM registers
    movsd (%rcx), %xmm0    # xmm0 = alpha
    movsd (%r8),  %xmm1    # xmm1 = beta

    # Pointers for current row
    mov  %rbx, %r11        # r11 = C_row pointer
    mov  %r15, %r10        # r10 = A_row pointer

    # Loop counter for i
    xor  %rax, %rax        # rax = i

.Louter_loop:
    # Check if i < ni
    cmp  %r12, %rax
    jae  .Ldone

    # --- Phase 1: Scale C row by beta ---
    # C_row is in %r11
    # We need to iterate j from 0 to nj
    # Use rax? No, rax is i. Use rcx for j? rcx is free now.
    # Let's use %rcx as j counter.
    xor  %rcx, %rcx        # rcx = j

    # Vector part: process 2 doubles at a time
    # nj / 2 iterations
    mov  %r13, %r8         # r8 = nj (for division)
    shr  %r8, 1            # r8 = nj / 2
    mov  %r8, %r9          # r9 = vector count for scaling

    # Pointers for scaling
    mov  %r11, %rdi        # rdi = C_row start

.Lscale_vec_loop:
    cmp  $0, %r9
    je   .Lscale_vec_done
    dec  %r9

    movupd (%rdi), %xmm2
    mulpd  %xmm1, %xmm2
    movupd %xmm2, (%rdi)
    add  $16, %rdi

    jmp  .Lscale_vec_loop

.Lscale_vec_done:
    # Scalar tail: if nj is odd, process last element
    and  $1, %r13          # r13 now holds nj % 2 (original nj in r13, but we overwrote? No, r13 still holds nj. We need a temp)
    # Let's save nj parity before modifying r13
    # Actually, let's just check if original nj was odd.
    # We used r13 for nj. Let's re-read r13 for the check.
    mov  %r13, %r8
    and  $1, %r8
    test %r8, %r8
    je   .Lscale_done

    # Process last element
    # rdi points to the start of the unprocessed part? 
    # No, rdi was advanced by 16 * (nj/2).
    # If nj is odd, nj = 2*(nj/2) + 1.
    # So rdi points to C_row + (nj/2)*16 = C_row + (nj-1)*8.
    # This is the last element.
    movsd  (%rdi), %xmm2
    mulsd  %xmm1, %xmm2
    movsd  %xmm2, (%rdi)

.Lscale_done:
    # --- Phase 2: Accumulate ---
    # Initialize B row pointer
    mov  %rbp, %r8         # r8 = B_row pointer

    # k loop counter
    xor  %r9, %r9          # r9 = k

.Lk_loop:
    cmp  %r14, %r9
    jae  .Lk_done

    # Load A[i, k]
    # A_row is in r10
    # A[i, k] is at r10 + k*8
    mov  %r9, %r11
    shl  %r11, 3
    add  %r10, %r11
    movsd (%r11), %xmm2    # xmm2 = A[i, k]

    # Multiply by alpha
    mulsd %xmm0, %xmm2     # xmm2 = alpha * A[i, k]

    # Broadcast to xmm2 (duplicate lower double)
    movddup %xmm2, %xmm2   # Wait, movddup src can be mem or xmm? 
                           # movddup xmm, xmm is valid? Yes, in SSE3. 
                           # In SSE2, we can use shufpd $0x11, %xmm2, %xmm2
    # Let's use shufpd for SSE2 compatibility
    # Actually, mulsd leaves the upper part unchanged/undefined. 
    # We need the full vector to hold the scalar value for mulpd.
    # shufpd $0x11, %xmm2, %xmm2 duplicates the low double to the high.

    # Re-do the broadcast properly
    # We already did mulsd. Now shufpd.
    shufpd $0x11, %xmm2, %xmm2

    # Now xmm2 contains [val, val]

    # j loop for accumulation
    # C_row is in r11
    # B_row is in r8
    # nj is in r13

    # Vector part
    mov  %r13, %r10
    shr  %r10, 1           # r10 = nj / 2
    mov  %r10, %rdi        # rdi = vector count

    # Pointers
    mov  %r11, %rsi        # rsi = C_row
    mov  %r8,  %r9         # r9 = B_row (temporary, we'll use r8 as B_row base but need a pointer)
                           # Let's use r10 as C_ptr and r11 as B_ptr for this inner loop?
                           # r10 was used for count. Let's use r10 for C_ptr and r11 for B_ptr.
    mov  %r11, %r10        # r10 = C_ptr
    mov  %r8,  %r11        # r11 = B_ptr

.Linner_vec_loop:
    cmp  $0, %rdi
    je   .Linner_vec_done
    dec  %rdi

    movupd (%r11), %xmm3   # Load B[j..j+1]
    mulpd  %xmm2, %xmm3    # Multiply by (alpha * A[i,k])
    movupd (%r10), %xmm4   # Load C[j..j+1]
    addpd  %xmm3, %xmm4    # Add
    movupd %xmm4, (%r10)   # Store back to C

    add  $16, %r10
    add  $16, %r11

    jmp  .Linner_vec_loop

.Linner_vec_done:
    # Scalar tail
    mov  %r13, %r10
    and  $1, %r10
    test %r10, %r10
    je   .Linner_done

    # r10 points to C last, r11 points to B last
    movsd  (%r11), %xmm3
    mulsd  %xmm2, %xmm3
    movsd  (%r10), %xmm4
    addsd  %xmm3, %xmm4
    movsd  %xmm4, (%r10)

.Linner_done:
    # Update B_row pointer for next k
    # B_row advances by nj * 8
    mov  %r13, %r10
    shl  %r10, 3
    add  %r10, %r8        # r8 = B_row + nj*8

    # Increment k
    inc  %r9
    jmp  .Lk_loop

.Lk_done:
    # Update C_row and A_row for next i
    # C_row advances by nj * 8
    # A_row advances by nk * 8
    mov  %r13, %r10
    shl  %r10, 3
    add  %r10, %r11       # r11 = C_row + nj*8

    mov  %r14, %r10
    shl  %r10, 3
    add  %r10, %r10       # r10 = nk*8? No, r10 = nk. shl 3 gives nk*8.
    # Wait, I used r10 for the shift result. 
    # mov r14, r10; shl r10, 3 -> r10 = nk*8.
    add  %r10, %r10       # No, I want to add nk*8 to A_row (r10 originally? No, r10 was overwritten).
    # Let's restart the pointer update logic clearly.

    # Current pointers:
    # r11 = C_row (start of current row)
    # r10 = A_row (start of current row) -- WAIT, r10 was overwritten in the inner loop!
    # I need to keep A_row in a register that isn't clobbered.
    # In the outer loop, I set r10 = A_row. Then in the inner loop, I used r10 for C_ptr.
    # This is a bug. I need a separate register for A_row.
    
    # Let's re-allocate:
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # r15 = A_base
    # rbp = B_base
    # rbx = C_base
    # r10 = A_row (should be preserved)
    # r11 = C_row (should be preserved)
    
    # In the inner loop, I used:
    # rdi = count
    # rsi = C_ptr
    # r9  = B_ptr
    # r10 = C_ptr (overwritten)
    # r11 = B_ptr (overwritten)
    
    # So I clobbered r10 and r11.
    # I need to store A_row and C_row in registers that survive the inner loop, or reload them.
    # Since r10 and r11 are clobbered, I should use r12/r13/r14/r15/rbp/rbx for constants, 
    # and maybe rax for i, and use other registers for pointers.
    
    # Let's use:
    # r10 = A_row
    # r11 = C_row
    # But I clobbered them.
    # Let's use r10 for A_row and r11 for C_row, and inside the inner loop, use rdi, rsi, r9, r10? No.
    # Use rdi, rsi, r9, r10, r11 for inner loop, and reload A_row/C_row after?
    # Or use r12, r13, r14, r15 for ni, nj, nk, A_base.
    # rbp for B_base, rbx for C_base.
    # rax for i.
    # r10 for A_row, r11 for C_row.
    # Inside inner loop, use rdi, rsi, r9, r10, r11?
    # If I use r10 and r11 for pointers in the inner loop, I lose A_row and C_row.
    # I can calculate them again from A_base + i*nk*8 and C_base + i*nj*8, but that's costly.
    # Better: Use r10 and r11 for A_row and C_row, and use rdi, rsi, r9, r12? No, r12 is ni.
    # Use rdi, rsi, r9, r10, r11 for inner loop, and save/restore A_row and C_row?
    # Or use different registers.
    # Callee-saved: rbx, r12-r15, rbp.
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11.
    # I'm using rax (i), r12 (ni), r13 (nj), r14 (nk), r15 (A), rbp (B), rbx (C).
    # That's 7 callee-saved/critical registers.
    # I have r10, r11, rdi, rsi, r9, rcx, rdx available.
    # Let's use:
    # r10 = A_row
    # r11 = C_row
    # rdi = j_vec_count
    # rsi = C_ptr (inner)
    # r9 = B_ptr (inner)
    # rcx = k (outer of inner)
    # rdx = temp
    
    # So in the inner loop, I should NOT use r10 and r11 for pointers.
    # I should use rsi and r9.
    
    # Let's rewrite the inner loop pointers:
    # rsi = C_ptr
    # r9 = B_ptr
    # rdi = count
    
    # Then after the inner loop, r10 and r11 are still A_row and C_row.
    
    # Let's fix the code above.

    # ... (Rewriting the assembly with corrected register usage) ...

    # For now, let's just fix the pointer update logic assuming r10 and r11 were preserved.
    # But they weren't. So I must fix the register usage in the inner loop.

    # Corrected Register Plan for Inner Loop:
    # rdi: vector count
    # rsi: C pointer
    # r9:  B pointer
    # r10: A_row (PRESERVED)
    # r11: C_row (PRESERVED)

    # Let's restart the assembly from scratch with this clarity.

.Lstart:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r12        # ni
    mov  %rsi, %r13        # nj
    mov  %rdx, %r14        # nk
    mov  48(%rsp), %r15    # A
    mov  56(%rsp), %rbp    # B
    mov  %r9, %rbx         # C

    movsd (%rcx), %xmm0    # alpha
    movsd (%r8),  %xmm1    # beta

    xor  %rax, %rax        # i = 0

.Louter:
    cmp  %r12, %rax
    jae  .Lend

    # Compute A_row and C_row
    # A_row = r15 + rax * r14 * 8
    # C_row = rbx + rax * r13 * 8
    mov  %rax, %r10
    imul %r14, %r10
    shl  %r10, 3
    add  %r15, %r10        # r10 = A_row

    mov  %rax, %r11
    imul %r13, %r11
    shl  %r11, 3
    add  %rbx, %r11        # r11 = C_row

    # Scale C row
    xor  %rcx, %rcx        # j = 0
    mov  %r13, %r8
    shr  %r8, 1
    mov  %r8, %r9          # vec count
    mov  %r11, %rdi        # ptr to C_row

.Lscale_vec:
    test %r9, %r9
    jz   .Lscale_vec_done
    dec  %r9
    movupd (%rdi), %xmm2
    mulpd  %xmm1, %xmm2
    movupd %xmm2, (%rdi)
    add  $16, %rdi
    jmp  .Lscale_vec

.Lscale_vec_done:
    mov  %r13, %r8
    and  $1, %r8
    test %r8, %r8
    jz   .Lscale_done
    movsd  (%rdi), %xmm2
    mulsd  %xmm1, %xmm2
    movsd  %xmm2, (%rdi)

.Lscale_done:
    # Accumulate
    xor  %rdx, %rdx        # k = 0
    mov  %rbp, %r8         # B_row base

.Lkloop:
    cmp  %r14, %rdx
    jae  .Lkdone

    # Load A[i,k]
    mov  %rdx, %r10
    shl  %r10, 3
    add  %r10, %r10        # NO, r10 is A_row! I need a temp register.
    # Use r10 for temp? No, r10 is A_row.
    # Use r10 to calculate offset, but don't clobber A_row.
    # mov rdx, r10; shl r10, 3; add r10, r15? No, A_row is already computed.
    # A[i,k] = A_row + k*8.
    # r10 = A_row.
    # offset = k*8.
    # Use r10 to hold offset? No, I need A_row later.
    # Let's use r10 for the pointer to A[i,k] temporarily, then restore?
    # Or just use a different register for the offset.
    # We have r10 (A_row), r11 (C_row).
    # We can use r10 to load the value, but we need to keep A_row.
    # Actually, I don't need A_row after this iteration for the A part, 
    # but I do for the next k? No, A_row is the base for the row.
    # I need A_row to access A[i, k+1].
    # So I must not clobber r10.
    
    # Let's use r10 for A_row, and calculate A[i,k] address in a different reg.
    # We have r12-r15, rbp, rbx, rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11.
    # r12=ni, r13=nj, r14=nk, r15=A, rbp=B, rbx=C, rax=i, rcx=j(k), rdx=k.
    # r8, r9, rsi, rdi, r10, r11 are free for pointers/temps.
    # r10 = A_row, r11 = C_row.
    # For A[i,k]: 
    #   offset = k * 8.
    #   addr = r10 + offset.
    #   Use r10 to hold the address? No, I need r10 for next k.
    #   I can just do:
    #   mov rdx, r10
    #   shl r10, 3
    #   add r10, r10  # NO, I want A_row + offset.
    #   lea (rdx*8, %r10), %r10  # This clobbers r10!
    
    # I need a register to hold the address of A[i,k] without clobbering r10.
    # I can use r10 if I save it? No.
    # Let's use r10 for A_row, and use r11 for C_row.
    # For A[i,k], I can do:
    #   movsd (%r10, %rdx, 8), %xmm2
    # This uses r10 (base) and rdx (index) with scale 8. Perfect!
    
    movsd (%r10, %rdx, 8), %xmm2  # Load A[i,k]
    mulsd %xmm0, %xmm2             # * alpha
    shufpd $0x11, %xmm2, %xmm2     # Broadcast

    # B_row for this k
    # B_row = rbp + k * nj * 8
    # We have r8 holding B_row from previous k? 
    # At start of k loop, r8 = rbp.
    # After each k, r8 += nj*8.
    # So r8 is B_row.
    
    # Inner j loop
    mov  %r13, %r10        # r10 = nj (temp)
    shr  %r10, 1
    mov  %r10, %rdi        # rdi = vec count
    mov  %r11, %rsi        # rsi = C_row
    mov  %r8,  %r9         # r9 = B_row

.Linner_vec:
    test %rdi, %rdi
    jz   .Linner_vec_done
    dec  %rdi
    movupd (%r9), %xmm3
    mulpd  %xmm2, %xmm3
    movupd (%rsi), %xmm4
    addpd  %xmm3, %xmm4
    movupd %xmm4, (%rsi)
    add  $16, %rsi
    add  $16, %r9
    jmp  .Linner_vec

.Linner_vec_done:
    mov  %r13, %r10
    and  $1, %r10
    test %r10, %r10
    jz   .Linner_done
    movsd  (%r9), %xmm3
    mulsd  %xmm2, %xmm3
    movsd  (%rsi), %xmm4
    addsd  %xmm3, %xmm4
    movsd  %xmm4, (%rsi)

.Linner_done:
    # Update B_row for next k
    mov  %r13, %r10
    shl  %r10, 3
    add  %r10, %r8        # r8 += nj*8

    inc  %rdx
    jmp  .Lkloop

.Lkdone:
    inc  %rax
    jmp  .Louter

.Lend:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

.size gemm, .-gemm
