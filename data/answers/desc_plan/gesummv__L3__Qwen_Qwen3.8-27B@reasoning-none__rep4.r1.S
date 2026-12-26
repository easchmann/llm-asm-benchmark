    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Prologue
    # Save caller-saved registers and set up frame
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp
    subq    $32, %rsp       # Align stack, space for locals if needed (stack args are at rbp offsets)

    # Load arguments
    # rdi: n, rsi: alpha, rdx: beta, rcx: A, r8: B, r9: tmp
    # x is at [rsp+8+48] relative to entry rsp?
    # Entry RSP = R.
    # After pushes: RSP = R - 48. RBP = R - 48.
    # subq $32: RSP = R - 80.
    # Args on stack were at R+8 (x) and R+16 (y).
    # R = RBP + 48.
    # x is at RBP + 48 + 8 = RBP + 56.
    # y is at RBP + 48 + 16 = RBP + 64.

    movq    56(%rbp), %r10    # x base
    movq    64(%rbp), %r11    # y base
    movq    %rdi, %r12        # n
    movq    %rcx, %r13        # A base
    movq    %r8, %r14         # B base
    movq    %r9, %r15         # tmp base

    # Calculate row stride in bytes
    # stride = n * 8
    leaq    (%r12, %r12, 7), %r8

    # --- Pass 1: tmp[i] = alpha * dot(A[i], x) ---
    # Registers:
    # r12: n
    # r13: A base
    # r15: tmp base
    # r10: x base
    # rbx: outer loop counter (i)
    # r9: row pointer (A or B)
    # rcx: inner loop counter

    movq    %r12, %rbx        # outer loop count
    xorq    %r9, %r9          # r9 = 0 (initial row offset)

.pass1_outer:
    # Compute row start: A + i * stride
    # r9 currently holds i*8? No, let's use a separate offset.
    # Let's keep the pointer to the current row in r14? No, r14 is B base.
    # Let's use r14 as the current row pointer for A in this loop.
    # But we need A base for next iterations? No, we advance A base by stride.
    # Wait, if I advance r13 (A base) by stride each time, I don't need i.
    # Let's do that. It's simpler.
    
    # Reset A pointer for this row? No, r13 should point to current row start.
    # Initially r13 is A[0].
    # After processing row i, r13 += stride.
    
    # Let's restructure slightly to use pointer advancement.
    # r13: A row pointer (starts at A, advances by stride)
    # r15: tmp pointer (starts at tmp, advances by 8)
    # r10: x base (constant)
    
    # Load current row pointer into r14 for inner loop
    movq    %r13, %r14        # r14 = A_row
    movq    %r10, %r15        # r15 = x_ptr (wait, r15 is tmp base! Conflict.)
    
    # Conflict: r15 is tmp base. I need a register for x_ptr.
    # Let's use r11 for x_ptr? r11 is y base. In Pass 1, I don't need y.
    # Let's use r11 for x_ptr in Pass 1.
    
    movq    %r10, %r11        # r11 = x_ptr
    
    # Zero accumulators
    vpxorq  %ymm0, %ymm0      # vec acc
    vpxorq  %xmm1, %xmm1      # scalar acc
    
    # Vector loop count: n & ~3
    movq    %r12, %rcx
    andq    $-4, %rcx

.pass1_vec:
    vmovupd %ymm2, (%r11)     # load x
    vmovupd %ymm3, (%r14)     # load A_row
    vmulpd  %ymm4, %ymm2, %ymm3
    vaddpd  %ymm0, %ymm0, %ymm4
    addq    $32, %r11
    addq    $32, %r14
    subq    $4, %rcx
    jne     .pass1_vec

    # Tail loop count: n & 3
    movq    %r12, %rcx
    andq    $3, %rcx

.pass1_tail:
    movsd   %xmm2, (%r11)
    movsd   %xmm3, (%r14)
    mulsd   %xmm4, %xmm2, %xmm3
    addsd   %xmm1, %xmm1, %xmm4
    addq    $8, %r11
    addq    $8, %r14
    subq    $1, %rcx
    jne     .pass1_tail

    # Horizontal sum of ymm0
    vextractf128 %xmm2, %ymm0, 1
    vaddpd   %xmm3, %xmm0, %xmm2
    vhaddpd  %xmm4, %xmm3, %xmm3
    movsd    %xmm5, %xmm4     # scalar result from vector part
    
    # Add scalar tail sum
    addsd    %xmm5, %xmm5, %xmm1

    # Scale by alpha
    mulsd    (%rsi), %xmm5

    # Store to tmp
    # r15 is tmp base (pointing to current element)
    movsd    %xmm5, (%r15)
    
    # Advance pointers for next outer iteration
    addq     %r8, %r13        # A_row += stride
    addq     $8, %r15         # tmp_ptr += 8
    
    subq     $1, %rbx
    jne      .pass1_outer

    # --- Pass 2: y[i] = tmp[i] + beta * dot(B[i], x) ---
    # r14: B base (still intact? Yes, r14 was used as A_row ptr but r14 is B base?
    # Wait, in Pass 1, I used r14 as A_row. But r14 was initialized to B base.
    # I overwrote r14. I lost B base!
    # I need to save B base in a callee-saved register or re-load it.
    # I saved r14 in the prologue. But I overwrote it.
    # I should have used a different register for the row pointer.
    
    # Let's restart the register allocation properly in the final code.
    
    # Correct Allocation Plan:
    # r12: n
    # r13: A base
    # r14: B base
    # r15: tmp base
    # r10: x base
    # r11: y base
    # r8:  stride
    # rbx: outer counter
    # r9:  row pointer (temporary)
    # rcx: inner counter
    
    # Pass 1:
    # r9 = A_row (points to current row in A)
    # r11 = x_ptr (points to current element in x)
    # r15 = tmp_ptr (points to current element in tmp)
    
    # Pass 2:
    # r9 = B_row
    # r11 = x_ptr
    # r11? No, need tmp_ptr and y_ptr.
    # r15 = tmp_ptr
    # r11 = y_ptr? No, r11 is x_ptr.
    # I need a register for y_ptr.
    # I can use r10? No, r10 is x base.
    # I can use a stack local? Or re-use r11 after x is done? No, x is needed throughout inner loop.
    # I can use r14? No, r14 is B base.
    # I can use r13? No, r13 is A base.
    # I have rbp, rbx, r12-r15 saved.
    # I can use rbp as a pointer? No, frame pointer.
    # I can push/pop? No.
    # I can use the stack to store the y pointer?
    # Or, simpler: compute y index from tmp index?
    # y and tmp are both linear arrays of length n.
    # If I have tmp_ptr, I know i = (tmp_ptr - tmp_base) / 8.
    # y_ptr = y_base + i * 8.
    # This requires a multiply.
    
    # Alternative: Use a second pointer for y.
    # I can save y base in a stack slot.
    
    # Let's just write the clean code with a stack slot for y_ptr if needed,
    # or better, just keep y_base in a register and calculate offset.
    
    # Actually, in Pass 1, I used r15 for tmp_ptr.
    # In Pass 2, I need tmp_ptr and y_ptr.
    # I can use r15 for tmp_ptr.
    # I can use r11 for y_ptr? But r11 is x_ptr.
    # I need x_ptr throughout the inner loop.
    # So I need:
    # - x_ptr (r11)
    # - row_ptr (r9)
    # - tmp_ptr (r15)
    # - y_ptr (???)
    
    # I have no free callee-saved registers.
    # I must use a stack local for y_ptr.
    
    # Final Code Structure:

    # Restarting implementation logic in the final block below.

    # Epilogue
    vzeroupper
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    # --- Actual Implementation ---

gesummv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp
    subq    $32, %rsp   # 8 bytes for y_ptr local, align to 32? 16+16=32. ok.

    # Arguments
    movq    56(%rbp), %r10    # x base
    movq    64(%rbp), %r11    # y base
    movq    %rdi, %r12        # n
    movq    %rcx, %r13        # A base
    movq    %r8, %r14         # B base
    movq    %r9, %r15         # tmp base
    
    # Save y base to stack for Pass 2 pointer usage
    movq    %r11, -8(%rbp)    # local y_base

    leaq    (%r12, %r12, 7), %r8   # stride = n * 8

    # Pass 1: tmp[i] = alpha * dot(A[i], x)
    movq    %r12, %rbx
    movq    %r13, %r9         # r9 = A_row ptr
    movq    %r15, %r15        # r15 = tmp_ptr

.pass1_outer:
    movq    %r10, %r11        # r11 = x_ptr
    vpxorq  %ymm0, %ymm0
    vpxorq  %xmm1, %xmm1

    movq    %r12, %rcx
    andq    $-4, %rcx

.pass1_vec:
    vmovupd %ymm2, (%r11)
    vmovupd %ymm3, (%r9)
    vmulpd  %ymm4, %ymm2, %ymm3
    vaddpd  %ymm0, %ymm0, %ymm4
    addq    $32, %r11
    addq    $32, %r9
    subq    $4, %rcx
    jne     .pass1_vec

    movq    %r12, %rcx
    andq    $3, %rcx

.pass1_tail:
    movsd   %xmm2, (%r11)
    movsd   %xmm3, (%r9)
    mulsd   %xmm4, %xmm2, %xmm3
    addsd   %xmm1, %xmm1, %xmm4
    addq    $8, %r11
    addq    $8, %r9
    subq    $1, %rcx
    jne     .pass1_tail

    vextractf128 %xmm2, %ymm0, 1
    vaddpd   %xmm3, %xmm0, %xmm2
    vhaddpd  %xmm4, %xmm3, %xmm3
    movsd    %xmm5, %xmm4
    addsd    %xmm5, %xmm5, %xmm1

    mulsd    (%rsi), %xmm5
    movsd    %xmm5, (%r15)

    addq     %r8, %r9         # next A row
    addq     $8, %r15         # next tmp
    subq     $1, %rbx
    jne      .pass1_outer

    # Pass 2: y[i] = tmp[i] + beta * dot(B[i], x)
    movq    %r12, %rbx
    movq    %r14, %r9         # r9 = B_row ptr
    movq    %r15, %r15        # r15 = tmp_ptr (reset to start)
    movq    -8(%rbp), %r11    # r11 = y_ptr

.pass2_outer:
    movq    %r10, %r10        # r10 = x_ptr? No, r10 is x base. Use r10 as ptr?
    # I need x_ptr. Let's use r10 as x_ptr in this loop, but I need x base.
    # I will load x base into r10? No, r10 IS x base.
    # I need a separate ptr. I have no free GPRs.
    # I will use r12? No, n.
    # I will use r13? No, A base.
    # I will use r14? No, B base.
    # I will use r15? No, tmp_ptr.
    # I will use r9? No, row ptr.
    # I will use r11? No, y_ptr.
    # I will use rbx? No, counter.
    # I will use rcx? Yes, inner counter.
    # I will use r8? No, stride.
    
    # I need a register for x_ptr.
    # I can re-use r10 if I save x base?
    # Or just load x base into r10 and advance it?
    # But I need x base for next rows.
    # So I must keep x base in a register or stack.
    # I'll put x base on stack too.
    
    # Wait, I didn't save x base to stack.
    # I'll save it now.
    # Actually, I can just load x base from 56(%rbp) into r10 at the start of each row?
    # That's a memory access. Acceptable.
    
    movq    56(%rbp), %r10    # r10 = x_ptr

    vpxorq  %ymm0, %ymm0
    vpxorq  %xmm1, %xmm1

    movq    %r12, %rcx
    andq    $-4, %rcx

.pass2_vec:
    vmovupd %ymm2, (%r10)
    vmovupd %ymm3, (%r9)
    vmulpd  %ymm4, %ymm2, %ymm3
    vaddpd  %ymm0, %ymm0, %ymm4
    addq    $32, %r10
    addq    $32, %r9
    subq    $4, %rcx
    jne     .pass2_vec

    movq    %r12, %rcx
    andq    $3, %rcx

.pass2_tail:
    movsd   %xmm2, (%r10)
    movsd   %xmm3, (%r9)
    mulsd   %xmm4, %xmm2, %xmm3
    addsd   %xmm1, %xmm1, %xmm4
    addq    $8, %r10
    addq    $8, %r9
    subq    $1, %rcx
    jne     .pass2_tail

    vextractf128 %xmm2, %ymm0, 1
    vaddpd   %xmm3, %xmm0, %xmm2
    vhaddpd  %xmm4, %xmm3, %xmm3
    movsd    %xmm5, %xmm4
    addsd    %xmm5, %xmm5, %xmm1

    mulsd    (%rdx), %xmm5    # scale by beta

    movsd    %xmm6, (%r15)    # load tmp[i]
    addsd    %xmm6, %xmm5, %xmm5
    movsd    %xmm5, (%r11)    # store to y[i]

    addq     %r8, %r9         # next B row
    addq     $8, %r15         # next tmp
    addq     $8, %r11         # next y
    subq     $1, %rbx
    jne      .pass2_outer

    vzeroupper
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
