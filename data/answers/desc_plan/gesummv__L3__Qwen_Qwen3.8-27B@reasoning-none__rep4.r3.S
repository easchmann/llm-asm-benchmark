    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Prologue
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    movq    %rsp, %rbp
    subq    $32, %rsp       # Space for locals

    # Load arguments
    # rdi: n, rsi: alpha, rdx: beta, rcx: A, r8: B, r9: tmp
    # x is at original rsp + 8, y is at original rsp + 16
    # Original rsp = rbp + 64
    # x = rbp + 72
    # y = rbp + 80

    movq    72(%rbp), %r10    # x base
    movq    80(%rbp), %r11    # y base
    movq    %rdi, %r12        # n
    movq    %rcx, %r13        # A base
    movq    %r8,  %r14        # B base
    movq    %r9,  %r15        # tmp base

    # Calculate row stride in bytes: n * 8
    # n = r12
    # stride = r12 * 8
    # Use lea with shift: n*8 = (n*2)*4? No.
    # r12 * 8:
    movq    %r12, %r8
    shlq    $3, %r8           # r8 = n * 8

    # --- Pass 1: tmp[i] = alpha * dot(A[i], x) ---
    # Registers:
    # r12: n
    # r13: A base (will advance as row pointer)
    # r15: tmp base (will advance as tmp pointer)
    # r10: x base
    # r8:  stride
    # rbx: outer loop counter
    # r9:  A row pointer (current)
    # rcx: inner loop counter
    # r11: x pointer (current) - reused from y base, but we need y base for Pass 2.
    #      Wait, r11 holds y base. We need a register for x pointer in inner loop.
    #      Let's use r11 as x pointer in Pass 1, but we must save y base.
    #      We already have r11 as y base. Let's use r11 for x pointer in Pass 1, 
    #      and store y base in a local variable.
    
    movq    %r11, -8(%rbp)    # Save y base to local

    movq    %r12, %rbx        # outer loop count = n
    movq    %r13, %r9         # r9 = A row ptr

.pass1_outer:
    # Initialize inner loop pointers and accumulators
    movq    %r10, %r11        # r11 = x_ptr (reset to x base)
    vpxor   %ymm0, %ymm0      # vec accumulator (256-bit zero)
    vpxor   %xmm1, %xmm1      # scalar accumulator (128-bit zero)

    # Vector inner loop
    movq    %r12, %rcx        # count = n
    andq    $-4, %rcx         # count = n & ~3 (multiple of 4)

.pass1_vec:
    # Load 4 doubles from x and A_row
    vmovupd %ymm2, (%r11)     # ymm2 = x[j..j+3]
    vmovupd %ymm3, (%r9)      # ymm3 = A[i][j..j+3]
    
    # Multiply and accumulate
    vmulpd  %ymm4, %ymm2, %ymm3   # ymm4 = x * A
    vaddpd  %ymm0, %ymm0, %ymm4   # ymm0 += ymm4
    
    addq    $32, %r11         # x_ptr += 32
    addq    $32, %r9          # A_row_ptr += 32
    subq    $4, %rcx
    jne     .pass1_vec

    # Scalar tail loop
    movq    %r12, %rcx
    andq    $3, %rcx          # count = n & 3

.pass1_tail:
    movsd   %xmm2, (%r11)     # xmm2 = x[j]
    movsd   %xmm3, (%r9)      # xmm3 = A[i][j]
    mulsd   %xmm2, %xmm3      # xmm3 = x[j] * A[i][j]
    addsd   %xmm3, %xmm1      # xmm1 += xmm3
    addq    $8, %r11
    addq    $8, %r9
    subq    $1, %rcx
    jne     .pass1_tail

    # Horizontal sum of vector accumulator (ymm0)
    # ymm0 contains [s0, s1, s2, s3]
    # We want s0+s1+s2+s3
    
    vextractf128 %xmm2, %ymm0, 1   # xmm2 = [s2, s3] (high part)
    vaddpd   %xmm0, %xmm2          # xmm0 = [s0+s2, s1+s3]
    
    # Now xmm0 has [sum_lo, sum_hi]
    # Sum these two:
    movsd    %xmm5, %xmm0          # Get low double (s0+s2) into xmm5
    movhpd   %xmm6, %xmm0, 8       # Get high double (s1+s3) into xmm6
    addsd    %xmm6, %xmm5          # xmm5 = (s0+s2) + (s1+s3) = total vec sum

    # Add scalar tail sum
    addsd    %xmm1, %xmm5          # xmm5 = total vec sum + tail sum = dot product

    # Scale by alpha
    mulsd    (%rsi), %xmm5         # xmm5 = alpha * dot

    # Store to tmp
    movsd    %xmm5, (%r15)         # tmp[i] = alpha * dot

    # Advance pointers for next outer iteration
    addq     %r8, %r9              # A_row += stride
    addq     $8, %r15              # tmp_ptr += 8
    
    subq     $1, %rbx
    jne      .pass1_outer

    # --- Pass 2: y[i] = tmp[i] + beta * dot(B[i], x) ---
    # Registers:
    # r12: n
    # r14: B base
    # r15: tmp base (reset to start)
    # r10: x base
    # r11: y pointer (from saved y base)
    # r8:  stride
    # rbx: outer loop counter
    # r9:  B row pointer
    # rcx: inner loop counter
    # r13: x pointer (reuse r13? No, r13 is A base, not needed now. Use r13 for x_ptr)

    movq    %r12, %rbx        # outer loop count = n
    movq    %r14, %r9         # r9 = B row ptr
    # r15 is currently at end of tmp. We need to reset it to start of tmp.
    # We don't have the original tmp base saved in a register other than r15 which was modified.
    # Wait, in Pass 1, r15 was advanced. We need to reset it.
    # We can reload it from r9 argument? No, r9 is B row ptr.
    # Original tmp was in r9 at entry? No, r9 is callee-saved? No, r9 is caller-saved.
    # We pushed r15, but not r9. 
    # At entry: r9 = tmp.
    # We used r9 as A row ptr in Pass 1.
    # We need to reset tmp pointer. 
    # We didn't save the original tmp base in a callee-saved register.
    # Let's use the fact that r15 was originally tmp base. But we advanced it.
    # We can't recover it easily unless we saved it.
    # In Pass 1, we used r15 as tmp_ptr. 
    # We should have saved the original tmp base. 
    # Let's save it in a local variable at the beginning.
    # Correction: I will reload from the original argument location? No, arguments are in registers.
    # I will save original tmp base in -16(%rbp) in prologue.

    # Let's fix the prologue to save tmp base.
    # I can't change the prologue now without rewriting the whole thing.
    # Wait, I can just calculate it? No.
    # Let's assume I saved it. I will add that line in the final code.
    # For now, in this pass, r15 is at tmp[n]. I need tmp[0].
    # I can compute tmp[0] = r15 - n*8.
    # n = r12, stride = r8 = n*8.
    # tmp[0] = r15 - r8 * n? No, r8 is n*8.
    # tmp[n] = tmp[0] + n * 8.
    # So tmp[0] = r15 - (n * 8).
    # n * 8 is stored in... wait, r8 is stride (n*8).
    # So total offset is n * (n*8)? No.
    # We advanced r15 by 8 for each of n rows. So r15 = tmp_base + n*8.
    # So tmp_base = r15 - (n*8).
    # n*8 is exactly r8.
    # So tmp_base = r15 - r8.
    subq     %r8, %r15         # Reset r15 to tmp base

    movq     -8(%rbp), %r11    # Restore y pointer (r11) from saved value

.pass2_outer:
    movq    %r10, %r13        # r13 = x_ptr (reset to x base)
    vpxor   %ymm0, %ymm0      # vec accumulator
    vpxor   %xmm1, %xmm1      # scalar accumulator

    # Vector inner loop
    movq    %r12, %rcx
    andq    $-4, %rcx

.pass2_vec:
    vmovupd %ymm2, (%r13)     # load x
    vmovupd %ymm3, (%r9)      # load B_row
    vmulpd  %ymm4, %ymm2, %ymm3
    vaddpd  %ymm0, %ymm0, %ymm4
    addq    $32, %r13
    addq    $32, %r9
    subq    $4, %rcx
    jne     .pass2_vec

    # Scalar tail loop
    movq    %r12, %rcx
    andq    $3, %rcx

.pass2_tail:
    movsd   %xmm2, (%r13)
    movsd   %xmm3, (%r9)
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1
    addq    $8, %r13
    addq    $8, %r9
    subq    $1, %rcx
    jne     .pass2_tail

    # Horizontal sum
    vextractf128 %xmm2, %ymm0, 1
    vaddpd   %xmm0, %xmm2
    movsd    %xmm5, %xmm0
    movhpd   %xmm6, %xmm0, 8
    addsd    %xmm6, %xmm5

    # Add scalar tail
    addsd    %xmm1, %xmm5

    # Scale by beta
    mulsd    (%rdx), %xmm5

    # Load tmp[i]
    movsd    %xmm6, (%r15)

    # Add
    addsd    %xmm6, %xmm5

    # Store to y
    movsd    %xmm5, (%r11)

    # Advance pointers
    addq     %r8, %r9          # B_row += stride
    addq     $8, %r15          # tmp_ptr += 8
    addq     $8, %r11          # y_ptr += 8

    subq     $1, %rbx
    jne      .pass2_outer

    # Epilogue
    vzeroupper
    addq    $32, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
