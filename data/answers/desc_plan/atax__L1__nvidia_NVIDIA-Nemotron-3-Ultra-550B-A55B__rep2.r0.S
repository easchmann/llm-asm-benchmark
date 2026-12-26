.section .text
.global atax
.type atax, @function

atax:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rcx, %r12        # x base pointer
    movq    %r8,  %r13        # y base pointer
    movq    %r9,  %r14        # tmp base pointer
    movq    %rdx, %r15        # A base pointer

    # Pre-compute constants
    movq    %rsi, %r11        # n
    shlq    $3, %r11          # R11 = n8 = n * 8 (bytes per row)

    movq    %rsi, %r10        # n
    shrq    $2, %r10          # R10 = n_vec = n / 4

    movq    %rsi, %r8
    andq    $3, %r8           # R8 = n_rem = n % 4

    # --- Zero y array ---
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r13, %r9         # y_ptr = y
    movq    %r10, %rcx        # vector loop count
.zero_vec:
    vmovupd %ymm0, (%r9)
    addq    $32, %r9
    decq    %rcx
    jnz     .zero_vec

    movq    %r8, %rcx         # remainder count
.zero_rem:
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    addq    $8, %r9
    decq    %rcx
    jnz     .zero_rem

    # --- Outer loop over rows (i = 0 to m-1) ---
    xorq    %rbx, %rbx        # i = 0
.outer_loop:
    # row_ptr = A + i * n8
    leaq    (%r15,%rbx,8), %rdx   # Actually need i * n8, not i*8
    # Wait, n8 is in R11, so:
    leaq    (%r15,%rbx,1), %rdx
    imulq   %r11, %rdx
    # Better: leaq (%r15, %rbx, 8) won't work with n8. Let me fix:
    # row_ptr = A + i * n8
    # Since n8 is in R11, we can do: leaq (%r15, %rbx, 8) if n8==8, but it's not.
    # Use: leaq (%r15, %rbx, 1) then add with scale? No.
    # Correct: leaq (%r15, %rbx, 8) is A + i*8. We need A + i*n8.
    # So: leaq (%r15, %rbx, 8) is wrong.
    # We can compute: imulq %r11, %rbx -> but rbx is loop counter.
    # Better: keep row_ptr in a register and increment by n8 each iteration.
    # But plan says: leaq (%r15, %rbx, 1) with scale? No.
    # Let me re-read plan: "lea RDX, [R15 + RBX*R11]" - this is not valid x86 addressing.
    # Valid addressing: base + index*scale + disp, scale = 1,2,4,8.
    # R11 is n8, not a valid scale. So we must compute i*n8 separately.
    # We can keep a running row_ptr that we increment by n8 each outer iteration.
    # Or use imul. Let's use a running pointer approach.

    # Actually, let's restart the outer loop with a running row_ptr.
    # But the plan uses RBX as i and computes address each time.
    # Since n8 is in R11, we can do:
    # movq %rbx, %rax; imulq %r11, %rax; leaq (%r15, %rax), %rdx
    # But that's slow. Better to maintain row_ptr in a register.

    # Let me adjust: use RBP as row_ptr? But RBP is callee-saved.
    # We have R12-R15 saved. RBX is used for i. We can use another register.
    # Actually, we can compute row_ptr = A + i*n8 using LEA with scaled index if we rearrange.
    # But n8 is arbitrary. So use imul or maintain row_ptr.

    # I'll maintain row_ptr in RDX across outer loop iterations.
    # Initialize before loop: row_ptr = A (RDX = R15)
    # Then each iteration: add n8 (R11) to RDX.
    # But plan uses RBX as i. Let's keep RBX as i and compute address with imul.
    # imul is fast enough on modern CPUs.

    # Let me rewrite the outer loop properly.
    # We'll use RBX as i, compute row_ptr = A + i*n8 using imul.
    # Since we're in the loop, we can do:
    # movq %rbx, %rax
    # imulq %r11, %rax
    # leaq (%r15, %rax), %rdx
    # But that clobbers RAX. RAX is caller-saved, fine.

    # Actually, looking at the plan again, it says:
    # "lea     RDX, [R15 + RBX*R11]" - this is pseudo-code.
    # In real x86, we need to multiply.
    # Let's do it with a running pointer to avoid imul in loop.

    # I'll restructure: before outer loop, set row_ptr = A (in RDX).
    # Then in loop, use RDX, then add R11 to RDX at end.
    # But we need row_ptr twice per iteration (dot product and update).
    # So we can save it or recompute.
    # Let's save row_ptr in a register, say RBP? But RBP is callee-saved.
    # We have no more callee-saved. Use a caller-saved like RAX, RCX, RDX, RSI, RDI, R8-R11.
    # R11 is n8. R10 is n_vec. R8 is n_rem. R9 is used for pointers.
    # We can use RSI? RSI holds n originally, but we saved n in R10/R8/R11.
    # Actually RSI is n, but we don't need original n anymore.
    # We can use RSI as row_ptr.
    # Or RDI (m). But we need m for loop bound.
    # Let's use RSI for row_ptr. We don't need n after precompute.
    # RDI is m, needed for loop bound.
    # So: before outer loop: movq %r15, %rsi  # row_ptr = A
    # Then in loop, use %rsi as row_ptr.
    # At end of loop: addq %r11, %rsi

    # But the plan uses RDX for row_ptr inside loops. Let's follow plan but fix addressing.
    # I'll use a running row_ptr in RDX, initialized before loop.
    # And use RBX as loop counter i.
    # At end of outer loop: addq %r11, %rdx; incq %rbx; cmp %rdi, %rbx; jl .outer_loop

    # But the plan computes row_ptr at start of each iteration via leaq.
    # Let me just implement with running pointer.

    # Actually, I already pushed registers and set up constants. Let me write the code sequentially.

    # We'll restart from after constant computation with a clean approach.

    # --- Zero y (already done) ---

    # Initialize row_ptr = A
    movq    %r15, %rdx        # row_ptr = A
    xorq    %rbx, %rbx        # i = 0

.outer_loop:
    # ---- (a) dot product: tmp[i] = row · x ----
    vxorpd  %ymm1, %ymm1, %ymm1       # vector accumulator = 0
    vxorpd  %xmm2, %xmm2, %xmm2       # scalar remainder accumulator = 0
    movq    %r12, %r9                 # x_ptr = x
    movq    %r10, %rcx                # vector loop count

.dot_vec:
    vmovupd (%rdx), %ymm0             # load 4 doubles from A
    vmulpd  (%r9), %ymm0, %ymm0       # multiply by x
    vaddpd  %ymm0, %ymm1, %ymm1       # accumulate
    addq    $32, %rdx
    addq    $32, %r9
    decq    %rcx
    jnz     .dot_vec

    movq    %r8, %rcx                 # remainder count
.dot_rem:
    vmovsd  (%rdx), %xmm0
    vmulsd  (%r9), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    addq    $8, %rdx
    addq    $8, %r9
    decq    %rcx
    jnz     .dot_rem

    # horizontal sum of YMM1 + XMM2 -> XMM1
    vextractf128 $1, %ymm1, %xmm3
    vaddpd       %xmm3, %xmm1, %xmm1
    vhaddpd      %xmm1, %xmm1, %xmm1
    vhaddpd      %xmm1, %xmm1, %xmm1
    vaddsd       %xmm2, %xmm1, %xmm1
    vmovsd       %xmm1, (%r14,%rbx,8)     # store tmp[i]

    # ---- (b) update y: y += A[i][:] * tmp[i] ----
    vbroadcastsd %xmm1, %ymm2            # YMM2 = {tmp[i], tmp[i], tmp[i], tmp[i]}

    # Reset row_ptr to start of this row
    # We need row_ptr = A + i*n8. We have current row_ptr at end of dot product = A + (i+1)*n8.
    # So we need to subtract n8, or we should have saved it.
    # Better: save row_ptr at start of iteration.
    # Let's use a register to hold row_start. We can use RAX (caller-saved).
    # At start of outer loop: movq %rdx, %rax  (row_start)
    # Then use %rax for update loop.
    # But we already modified %rdx in dot product.
    # So we need to save row_ptr before dot product.
    # Let's restructure: at top of outer_loop, save row_ptr in RAX.
    # But we're already in the loop. Let me rewrite the outer loop properly.

    # I'll restart the outer loop section with proper register usage.
    # We'll use:
    # RBX = i
    # RDX = row_ptr (running, updated each iteration)
    # At start of iteration, row_ptr points to row i.
    # We need it for both dot and update.
    # So we can copy to another register for update, or reset after dot.
    # After dot product, RDX points to row i+1 start (since we added n*8).
    # Actually, dot product loop adds 32 per vector iter and 8 per rem iter.
    # Total added = n_vec*32 + n_rem*8 = (n/4)*32 + (n%4)*8 = 8*n = n8.
    # So after dot product, RDX = row_ptr + n8 = start of next row.
    # For update, we need start of current row = RDX - n8.
    # We can compute: leaq -(%r11, %rdx), %rax? Or subq %r11, %rdx then use, then add back.
    # But we need RDX for next iteration anyway.
    # So: subq %r11, %rdx  # back to current row start
    # use RDX for update
    # then addq %r11, %rdx # to next row (but we already have it at next row start after dot)
    # Actually after dot, RDX is at next row. So for update we need current row = RDX - n8.
    # Let's do: leaq (%rdx, %r11, -1), %rax? Not valid.
    # leaq -32(%rdx) no.
    # Use: movq %rdx, %rax; subq %r11, %rax; then use %rax for update.
    # Then after update, RDX is already at next row, good for next iteration.
    # But we also have RBX as i. We can compute row_start = A + i*n8 using imul.
    # Let's do that: at start of update, compute row_start = A + i*n8.
    # Since we have R15=A, R11=n8, RBX=i.
    # movq %rbx, %rax; imulq %r11, %rax; leaq (%r15, %rax), %rax
    # Then use %rax for update.
    # This avoids saving/restoring and is clean.

    # Let's do that.

    # Compute row_start for update
    movq    %rbx, %rax
    imulq   %r11, %rax
    leaq    (%r15, %rax), %rax        # row_start = A + i*n8

    movq    %r13, %r9                 # y_ptr = y
    movq    %r10, %rcx                # vector loop count

.upd_vec:
    vmovupd (%rax), %ymm0             # load A[i][j..j+3]
    vmulpd  %ymm2, %ymm0, %ymm0       # * tmp[i]
    vaddpd  (%r9), %ymm0, %ymm0       # + y[j..j+3]
    vmovupd %ymm0, (%r9)              # store back
    addq    $32, %rax
    addq    $32, %r9
    decq    %rcx
    jnz     .upd_vec

    movq    %r8, %rcx                 # remainder count
.upd_rem:
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0       # * tmp[i] (scalar)
    vaddsd  (%r9), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9)
    addq    $8, %rax
    addq    $8, %r9
    decq    %rcx
    jnz     .upd_rem

    # next row
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .outer_loop

    # --- epilogue ---
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size atax, .-atax
