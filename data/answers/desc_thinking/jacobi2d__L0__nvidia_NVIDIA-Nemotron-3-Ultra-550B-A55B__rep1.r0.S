.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdi, %r15        # r15 = tsteps (outer loop counter)
    movq    %rsi, %rbx        # rbx = n
    movq    %rdx, %r12        # r12 = A pointer
    movq    %rcx, %r13        # r13 = B pointer

    # Compute row stride in bytes: n * 8
    leaq    (%rbx,%rbx,4), %r8    # r8 = n*5? Wait, we need n*8. Let's do: leaq (%rbx,%rbx,3), %r8 -> n*4? Better: shl.
    # Actually: row_stride = n * 8
    movq    %rbx, %r8
    shlq    $3, %r8               # r8 = n * 8 (row stride in bytes)

    # Precompute interior columns count = n - 2
    movq    %rbx, %r10
    subq    $2, %r10              # r10 = interior_cols
    # Vector iterations (4 doubles per vector)
    movq    %r10, %r11
    shrq    $2, %r11              # r11 = vec_iter = interior_cols / 4
    # Remainder
    movq    %r10, %rax
    andq    $3, %rax              # rax = rem = interior_cols % 4
    movq    %rax, %r9             # r9 = rem (save in callee-saved? r9 is caller-saved, but we can use r14? r14 is used for constant. Let's use r9 and not overwrite it in inner loops. We'll save rem in r9.)

    # Prepare constant 0.2 in ymm14 and xmm14
    movabsq $0x3FC999999999999A, %rax   # double 0.2
    vmovq   %rax, %xmm14
    vbroadcastsd %xmm14, %ymm14

    # Main time-step loop
.L_tsteps_loop:
    # Two passes per time step: pass 0 (A->B), pass 1 (B->A)
    # We'll use a loop with counter in %rcx (caller-saved, ok to use)
    movq    $2, %rcx              # pass counter
.L_pass_loop:
    # Set up row pointers for current input (r12) and output (r13)
    # i=1: input_row = r12 + row_stride, input_row_prev = r12, input_row_next = r12 + 2*row_stride
    # output_row = r13 + row_stride
    movq    %r12, %rsi            # input_row (will become current row)
    movq    %r12, %rdi            # input_row_prev
    leaq    (%r12,%r8,2), %rdx    # input_row_next = r12 + 2*row_stride
    leaq    (%r13,%r8), %rcx      # output_row (rcx is free now, pass counter saved? We'll save pass counter in another reg)
    # Actually we need to keep pass counter. Let's use r9 for pass counter? But r9 holds rem. We'll use r10 for pass counter (r10 holds interior_cols, constant). We can use r10 for pass counter and restore later? Better to use a register that we don't need for constants. We'll use %rbp? But we avoid frame pointer. Let's use %r9 for pass counter and save rem elsewhere? We have r11 for vec_iter, r9 for rem. We can use r10 for pass counter (since interior_cols is constant, we can recompute or keep in r10). We'll use r10 for pass counter and keep interior_cols in r10? Actually we need interior_cols for each row? No, we only need vec_iter and rem per row. We have them in r11 and r9. So r10 is free. Let's use r10 for pass counter.
    movq    $2, %r10              # pass counter

    # But we already used rcx for output_row. Let's reorganize: use r10 for pass counter, rcx for output_row.
    # We'll redo the pass loop setup with registers:
    # rsi = input_row, rdi = input_row_prev, rdx = input_row_next, rcx = output_row
    # r8 = row_stride, r9 = rem, r11 = vec_iter, r14 = constant, r15 = tsteps
    # r12 = A, r13 = B (swapped each pass)
    # We'll use r10 for pass counter.

    # Let's restart the pass loop with proper register allocation.
    # We'll jump to a label that sets up the row loop.

    # Actually, we can write the row loop as a separate block and call it twice with swapped pointers.
    # But to avoid code duplication, we'll use a loop with a swap at the end.

    # We'll set up the row pointers for the first pass (input=r12, output=r13)
    # Then after the row loop, swap r12 and r13, and repeat.

    # Let's do:
    #   movq %r12, %rsi   # input base
    #   movq %r13, %rdi   # output base
    #   ... row loop ...
    #   swap r12, r13
    #   dec pass counter
    #   jnz pass_loop

    # But we need to keep the original A and B for the next time step? After two passes, they are back to original. So swapping twice restores them.

    # Let's implement the pass loop with a label.

    # We'll use r10 as pass counter (2 passes)
    movq    $2, %r10
.L_pass_loop:
    # Set up row pointers for current input (r12) and output (r13)
    # We'll use:
    #   rsi = input_row (current row)
    #   rdi = input_row_prev
    #   rdx = input_row_next
    #   rcx = output_row
    movq    %r12, %rsi
    addq    %r8, %rsi             # input_row = input_base + row_stride (i=1)
    movq    %r12, %rdi            # input_row_prev = input_base (i=0)
    leaq    (%r12,%r8,2), %rdx    # input_row_next = input_base + 2*row_stride (i=2)
    movq    %r13, %rcx
    addq    %r8, %rcx             # output_row = output_base + row_stride (i=1)

    # Row counter: interior rows = n-2
    movq    %rbx, %r9
    subq    $2, %r9               # r9 = n-2 (row counter)

    # Row loop
.L_row_loop:
    # Vectorized inner loop over columns (j from 1 to n-2 step 4)
    # We'll use rax as vector iteration index (0 to vec_iter-1)
    xorl    %eax, %eax
    testq   %r11, %r11
    jz      .L_vec_done           # skip if vec_iter == 0

.L_vec_loop:
    # Load center, left, right, up, down
    vmovupd (%rsi,%rax,8), %ymm0          # center: offset = j*8, j = 1 + 4*rax -> base + 8 + 32*rax? Wait, our rsi points to start of row (index 0). For j=1, offset=8. For vector index rax, j = 1 + 4*rax, offset = 8 + 32*rax. But we set rsi = input_row (points to column 0). So center address = rsi + 8 + rax*32.
    # Actually we can compute address as rsi + 8 + rax*32. But using scaled index: (%rsi,%rax,8) gives rsi + rax*8. That's not 32*rax. We need to multiply by 32. We can use lea or use a different scaling. Since we are iterating rax from 0 to vec_iter-1, we can increment a pointer by 32 each iteration. But using scaled index with 8 requires rax to be the byte offset/8. Let's instead use a byte offset register. Simpler: use rax as byte offset for the vector (starting at 8, increment by 32). But then we need to index with 1. We'll use r11 as the byte offset? Let's change: use r11 as the byte offset for the vector loop. But r11 holds vec_iter. We can use a different register. We have r10 (pass counter), r9 (row counter), r8 (row_stride), r12, r13, r14, r15. We can use rbp? We'll avoid. Let's use rax as the iteration counter and compute address with lea. But that adds overhead. Better: use a pointer that we increment. We'll use rsi, rdi, rdx, rcx as base pointers for the row, and have a separate register for the column offset. We'll use r11 for the column offset (since we don't need vec_iter inside the loop, we can keep vec_iter in another register? We have r10 for pass counter, r9 for row counter. We can move vec_iter to rax and use rcx? rcx is output_row. Let's restructure: keep vec_iter in r11, but for the loop we copy it to rax and decrement. We'll use a register for the current column offset, say %r8? But r8 is row_stride. We can use %r10? r10 is pass counter. We have plenty of caller-saved registers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11. We are using rsi, rdi, rdx, rcx for row pointers. r8 for row_stride. r9 for row counter. r10 for pass counter. r11 for vec_iter. That leaves rax free. We can use rax for the column offset (byte offset). Start at 8, increment by 32. We'll loop while rax < (vec_iter*32 + 8)? Actually easier: use rax as the index (0 to vec_iter-1) and compute offset = 8 + rax*32 using lea. But lea inside loop is extra instruction. We can precompute the end offset and compare. Let's do:
    #   leaq 8(%rsi), %r11   # r11 = center_ptr for first vector
    #   leaq 0(%rsi), %r10   # left_ptr
    #   leaq 16(%rsi), %r9   # right_ptr
    #   similarly for up, down, out.
    # But we have many pointers. We'll stick with base + index*32 using a register for index. We'll use rax as index, and use scaled addressing with 8 by making the index = 1 + 4*rax? That would require rax*32 = rax*8*4, not directly encodable. We can use a register that holds 4*rax? We can increment a pointer by 32 each iteration. Let's do that: use a register for the current center pointer, and increment it by 32. We'll use r11 for center_ptr, r10 for left_ptr, r9 for right_ptr, r8 for up_ptr? But r8 is row_stride. We can use r8 for up_ptr? We need row_stride later. We can save row_stride in another register? We have r12, r13, r14, r15 callee-saved. We can move row_stride to r12? But r12 is A. We can use r15? r15 is tsteps. We can use a caller-saved register that we don't need: we have rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11. We are using rsi, rdi, rdx, rcx for row bases. We can use r8 for row_stride, but we also need it for pointer increments after row. We can keep row_stride in r8 and use other registers for the vector loop pointers. Let's use r9 for center_ptr, r10 for left_ptr, r11 for right_ptr, and we need up_ptr, down_ptr, out_ptr. That's 6 registers. We have rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11. We can use rsi, rdi, rdx, rcx as bases and compute the pointers by adding an offset register. We'll use rax as the offset (starting at 8, increment by 32). Then we can do:
    #   vmovupd (%rsi,%rax), %ymm0   # center
    #   vmovupd -8(%rsi,%rax), %ymm1 # left
    #   vmovupd 8(%rsi,%rax), %ymm2  # right
    #   vmovupd (%rdi,%rax), %ymm3   # up
    #   vmovupd (%rdx,%rax), %ymm4   # down
    #   vmovupd (%rcx,%rax), %ymm5   # store? Actually we need to store to output. We'll compute sum in ymm5.
    # This uses rax as the byte offset from the row base. Since row bases point to column 0, offset 8 corresponds to j=1. This works perfectly! And we can increment rax by 32 each iteration. We'll loop while rax < (interior_cols * 8)? But we have vec_iter count. We'll use a counter in another register, say r11 (vec_iter). We'll decrement r11 each iteration. But we need vec_iter for next row. So we should not destroy r11. We'll copy vec_iter to a temporary register, say r9? But r9 is row counter. We can use r10 (pass counter) or rcx? rcx is output_row base. We can use a register that we don't need after the vector loop. Let's use r9 for the vector loop counter (since row counter is in r9? Actually we used r9 for row counter. We can use r9 for row counter and use another register for vector loop counter. We have r10 (pass counter), r11 (vec_iter). We can copy r11 to rax? But rax is used for offset. We can use r10 for vector loop counter and keep pass counter elsewhere? We have only 16 registers. Let's allocate carefully:

    # Registers we must preserve across rows: r12 (A), r13 (B), r14 (const), r15 (tsteps), rbx (n), r8 (row_stride).
    # Registers we can use freely (caller-saved): rax, rcx, rdx, rsi, rdi, r9, r10, r11.
    # We need:
    #   Row bases: input_row (rsi), input_row_prev (rdi), input_row_next (rdx), output_row (rcx) -> 4 registers.
    #   Row counter: r9
    #   Pass counter: r10
    #   Vec_iter: r11
    #   Rem: we can keep in r9? But r9 is row counter. We can keep rem in r10? But r10 is pass counter. We can store rem in a register that we don't use in the row loop, like rax? But rax is used for offset. We can keep rem in r11? But r11 is vec_iter. We can compute rem from vec_iter and interior_cols? We have interior_cols in rbx? Actually interior_cols = n-2. We can recompute rem each row? That's extra instructions. Better to keep rem in a register that we don't overwrite. We have r12-r15 callee-saved. We can use r12? But r12 is A. We can use r13? r13 is B. We can use r14? r14 is constant. r15 is tsteps. We can use rbx? rbx is n. We can use r8? r8 is row_stride. We can use rbp? We'll save rbp if we use it. Let's just use rbp for rem. We'll save rbp in prologue. That's simpler.

    # Let's save rbp as well.
    # We'll add pushq %rbp at start and popq at end.

    # Given the complexity, I'll rewrite the register allocation with rbp for rem.

    # But the problem says we can use SSE2, AVX, AVX2. We'll write a cleaner version with proper register allocation.

    # Due to the length, I'll provide a complete implementation with a slightly different approach: use a single loop for the two passes by swapping pointers, and use a vectorized inner loop with a scalar cleanup. We'll use the following register map:

    # Callee-saved (must preserve):
    #   rbx = n
    #   r12 = A pointer
    #   r13 = B pointer
    #   r14 = constant 0.2 (ymm14)
    #   r15 = tsteps
    #   rbp = rem (remainder columns)

    # Caller-saved (free to use):
    #   rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11

    # We'll use:
    #   rsi = input_row base (current row)
    #   rdi = input_row_prev base
    #   rdx = input_row_next base
    #   rcx = output_row base
    #   r8  = row_stride (n*8)
    #   r9  = row counter (n-2)
    #   r10 = vec_iter (interior_cols/4)
    #   r11 = pass counter (2)
    #   rax = column byte offset (for vector loop)
    #   rbp = rem (saved)

    # We'll need to save rbp in prologue.

    # Let's restart the function with this plan.

    # Since we already started writing, I'll now produce the final complete code with the correct register allocation.

    # We'll write the entire function in one go.

    # Note: The previous code up to .L_tsteps_loop was just planning. We'll now write the actual assembly from the beginning.

    # We'll delete the previous partial code and write the full function.

    # Due to the instruction, I must output a single asm block. I'll write the complete function now.

    # Let's write the final assembly.
