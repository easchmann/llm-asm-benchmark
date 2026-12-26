```asm
    .text
    .globl spmv
    .type spmv, @function

spmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r12          # extra save for frame? No, %r12 is already saved. Let's use %r12 for i.
    # Actually, the above pushes %r12 twice? No, I pushed %r12, %r13, %r14, %r15, %r10, %r11.
    # I need to save all callee-saved registers I use: rbx, r12-r15, rbp (not used), r10, r11 are caller-saved.
    # Wait, System V ABI callee-saved: rbx, rbp, r12, r13, r14, r15, rsp.
    # I am using rbx, r12, r13, r14, r15.
    # I also use r10 and r11 which are caller-saved, so I don't strictly need to save them unless I overwrite and want to restore? No, caller-saved are clobbered by the callee, so I don't need to save them.
    # However, my prologue above pushes r10 and r11 unnecessarily. Let's clean up.

    # Let's rewrite the prologue cleanly.
    # Restore the pushed regs from the above bad prologue logic? No, let's just write correct assembly from scratch in the output.
    # I will discard the draft above and write the final code directly.

    # Correct Prologue:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Map arguments to registers
    movq    %rdi, %r12      # r12 = nrows
    movq    %rdx, %rbx      # rbx = rowptr
    movq    %rcx, %r13      # r13 = col
    movq    %r8,  %r14      # r14 = val
    movq    %r9,  %r15      # r15 = x
    movq    16(%rsp), %r10  # r10 = y (since 5 args in regs, 6th is at [rsp+8] after pushing 5 regs? 
                             # Wait. 
                             # Initial RSP. 
                             # Args: rdi, rsi, rdx, rcx, r8, r9, [rsp] (y).
                             # I pushed 5 registers. New RSP = Old RSP - 40.
                             # The stack argument y is at Old RSP + 8.
                             # So relative to new RSP, it is New RSP + 40 + 8 = New RSP + 48.
                             # Let's verify:
                             # push rbx (8)
                             # push r12 (8)
                             # push r13 (8)
                             # push r14 (8)
                             # push r15 (8)
                             # Total 40 bytes.
                             # [Old RSP] = y
                             # [New RSP + 40] = y
                             # So movq 40(%rsp), %r10 is correct.
    # Correction: movq 40(%rsp), %r10

    movq    $0, %rax        # rax = i (row index)

.outer_loop:
    cmpq    %rax, %r12
    jge     .done

    # Load start and end indices for row i
    # rowptr + 8*i
    leaq    (%rbx, %rax, 8), %rcx
    movq    (%rcx), %rdx         # rdx = start_idx
    movq    8(%rcx), %r11        # r11 = end_idx

    # Check if row is empty
    cmpq    %rdx, %r11
    je      .store_zero

    # Initialize accumulators to 0.0
    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    # k = start_idx, count = end_idx - start_idx
    movq    %rdx, %rcx           # rcx = k
    subq    %rdx, %r11           # r11 = count

.inner_loop:
    cmpq    $4, %r11
    jl      .inner_tail

    # Unroll by 4
    # Process k, k+1, k+2, k+3
    
    # Element 0
    movq    (%r13, %rcx, 8), %rax   # rax = col[k]
    movsd   (%r14, %rcx, 8), %xmm4  # xmm4 = val[k]
    movsd   (%r15, %rax, 8), %xmm5  # xmm5 = x[col[k]]
    mulsd   %xmm5, %xmm4            # xmm4 = val * x
    addsd   %xmm4, %xmm0            # s0 += ...

    # Element 1
    movq    8(%r13, %rcx, 8), %rax  # rax = col[k+1]
    movsd   8(%r14, %rcx, 8), %xmm4 # xmm4 = val[k+1]
    movsd   (%r15, %rax, 8), %xmm5  # xmm5 = x[col[k+1]]
    mulsd   %xmm5, %xmm4            # xmm4 = val * x
    addsd   %xmm4, %xmm1            # s1 += ...

    # Element 2
    movq    16(%r13, %rcx, 8), %rax # rax = col[k+2]
    movsd   16(%r14, %rcx, 8), %xmm4# xmm4 = val[k+2]
    movsd   (%r15, %rax, 8), %xmm5  # xmm5 = x[col[k+2]]
    mulsd   %xmm5, %xmm4            # xmm4 = val * x
    addsd   %xmm4, %xmm2            # s2 += ...

    # Element 3
    movq    24(%r13, %rcx, 8), %rax # rax = col[k+3]
    movsd   24(%r14, %rcx, 8), %xmm4# xmm4 = val[k+3]
    movsd   (%r15, %rax, 8), %xmm5  # xmm5 = x[col[k+3]]
    mulsd   %xmm5, %xmm4            # xmm4 = val * x
    addsd   %xmm4, %xmm3            # s3 += ...

    addq    $4, %rcx              # k += 4
    subq    $4, %r11              # count -= 4
    jmp     .inner_loop

.inner_tail:
    # Process remaining 1-3 elements
    # Only using xmm0 for accumulation in tail to keep it simple, or distribute? 
    # Just use xmm0 for all remaining, it's sequential.
.tail_loop:
    cmpq    $0, %r11
    je      .inner_end
    movq    (%r13, %rcx, 8), %rax
    movsd   (%r14, %rcx, 8), %xmm4
    movsd   (%r15, %rax, 8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm0
    addq    $1, %rcx
    subq    $1, %r11
    jmp     .tail_loop

.inner_end:
    # Sum s0 + s1 + s2 + s3
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm0

    # Store to y[i]
    movsd   %xmm0, (%r10, %rax_old_index, 8) # Wait, rax was clobbered in loop. Need to save i or compute y addr.
    # I didn't save i in a register separate from loop vars? 
    # r12 is nrows. rax was used for col index. 
    # I need the row index i to compute y[i]. 
    # I can compute it from rcx? No, rcx is k.
    # I should have saved i. Let's use %r11 for i? No, r11 is count.
    # Let's re-evaluate register allocation.
    # r12: nrows
    # rbx: rowptr
    # r13: col
    # r14: val
    # r15: x
    # r10: y
    # We need 'i' for y[i].
    # Let's use %r11 for 'i' in the outer loop? 
    # If I use r11 for i, then in inner loop I need count and k.
    # Let's use %rax for i? No, rax is clobbered.
    # Let's use %rbp? Caller saved? No, rbp is callee saved. 
    # Let's just use %r11 for i, and put count in %rax? 
    # Let's stick to the plan but fix the 'i' tracking.
    # I will use %r11 for i.
    # Then I need a new register for count. %rax is available? It gets clobbered by col load.
    # Let's use %rcx for k, %rdx for count? 
    # But rdx is used for start_idx.
    # Let's use %r11 for i.
    # Inner loop: 
    # k in %rcx.
    # end_idx in %rdx.
    # count = rdx - rcx. Can I use a register for count? 
    # We have rsi (ncols, unused), rdi (nrows, unused in loop if r12 has it), r8, r9 (unused).
    # Let's use %r8 for count? It's caller-saved, so I can use it freely.
    # Or just compute (rdx - rcx) each time? That's an extra sub.
    # Let's use %r8 for count.

    # Re-doing register map for the final code:
    # r12: nrows
    # rbx: rowptr
    # r13: col
    # r14: val
    # r15: x
    # r10: y
    # r11: i (row index)
    # rcx: k (inner loop index)
    # rdx: end_idx
    # r8:  count (inner loop remaining)
    # rax: temp for col index
    # xmm0-3: accumulators
    # xmm4, xmm5: temps

    # This looks solid. I will implement this in the final block.

    jmp     .next_row

.store_zero:
    movsd   .LC0(%rip), (%r10, %r11, 8)  # Need a zero constant. Or use xorpd + movsd.
    # Better: 
    # xorpd %xmm0, %xmm0
    # movsd %xmm0, (%r10, %r11, 8)
    jmp     .next_row

.next_row:
    addq    $1, %r11
    jmp     .outer_loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
.LC0:
    .long   0                   # low 32 bits
    .long   0                   # high 32 bits
    .size   .LC0, 8

# Wait, I need to output the corrected assembly based on the "Re-doing register map" section.
# I will write the full corrected code now.

/* Final Implementation Structure */
    .text
    .globl spmv
    .type spmv, @function
    .section .rodata
.LC_zero:
    .long   0
    .long   0
    .text

spmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # r12 = nrows
    movq    %rdx, %rbx      # rbx = rowptr
    movq    %rcx, %r13      # r13 = col
    movq    %r8,  %r14      # r14 = val
    movq    %r9,  %r15      # r15 = x
    movq    40(%rsp), %r10  # r10 = y (5 pushed regs = 40 bytes offset)
    movq    $0, %r11        # r11 = i

.outer_loop:
    cmpq    %r11, %r12
    jge     .done

    # rowptr + 8*i
    leaq    (%rbx, %r11, 8), %rcx
    movq    (%rcx), %rdx        # rdx = start_idx
    movq    8(%rcx), %r8        # r8 = end_idx (temporarily use r8 for end, then compute count)

    cmpq    %rdx, %r8
    je      .store_zero

    # count = end - start
    subq    %rdx, %r8           # r8 = count

    xorpd   %xmm0, %xmm0
    xorpd   %xmm1, %xmm1
    xorpd   %xmm2, %xmm2
    xorpd   %xmm3, %xmm3

    movq    %rdx, %rcx          # rcx = k

.inner_loop:
    cmpq    $4, %r8
    jl      .inner_tail

    # k+0
    movq    (%r13, %rcx, 8), %rax
    movsd   (%r14, %rcx, 8), %xmm4
    movsd   (%r15, %rax, 8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm0

    # k+1
    movq    8(%r13, %rcx, 8), %rax
    movsd   8(%r14, %rcx, 8), %xmm4
    movsd   (%r15, %rax, 8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm1

    # k+2
    movq    16(%r13, %rcx, 8), %rax
    movsd   16(%r14, %rcx, 8), %xmm4
    movsd   (%r15, %rax, 8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2

    # k+3
    movq    24(%r13, %rcx, 8), %rax
    movsd   24(%r14, %rcx, 8), %xmm4
    movsd   (%r15, %rax, 8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3

    addq    $4, %rcx
    subq    $4, %r8
    jmp     .inner_loop

.inner_tail:
    cmpq    $0, %r8
    je      .inner_end
    movq    (%r13, %rcx, 8), %rax
    movsd   (%r14, %rcx, 8), %xmm4
    movsd   (%r15, %rax, 8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm0
    addq    $1, %rcx
    subq    $1, %r8
    jmp     .inner_tail

.inner_end:
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm0
    movsd   %xmm0, (%r10, %r11, 8)

    jmp     .next_row

.store_zero:
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r10, %r11, 8)

.next_row:
    addq    $1, %r11
    jmp     .outer_loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size spmv, .-spmv
