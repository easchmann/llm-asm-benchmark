.text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14         # tsteps
    movq %rsi, %r15         # n
    movq %rdx, %r12         # A
    movq %rcx, %r13         # B

    # n_float = n * 8 (bytes per row)
    movq %rsi, %rax
    shlq $3, %rax
    movq %rax, %r8          # r8 = n_float

    # total_bytes = n * n * 8
    imulq %rsi, %rax        # rax = n * n
    shlq $3, %rax
    movq %rax, %r9          # r9 = total_bytes (unused but kept)

    # Broadcast 0.2 to xmm0 (for 128-bit operations)
    vmovss .LC0(%rip), %xmm0
    vbroadcastsd %xmm0, %xmm0   # xmm0 = {0.2, 0.2}

    # If tsteps is odd, swap A and B so that after even number of steps we end in original arrays.
    testb $1, %r14b
    jz .L_even_tsteps
    movq %r12, %rax
    movq %r13, %r12
    movq %rax, %r13
.L_even_tsteps:

    # Each iteration of outer loop does two Jacobi steps: src->dst, then dst->src.
    shrq $1, %r14           # r14 = tsteps / 2
    testq %r14, %r14
    jz .L_done

    # r12 = current read pointer (src), r13 = current write pointer (dst)
.L_outer_loop:
    # Loop over interior rows i = 1 .. n-2
    movq $1, %rax           # i = 1
    leaq -1(%r15), %rbx     # rbx = n-1 (exclusive upper bound)

.L_i_loop:
    cmpq %rbx, %rax
    jge .L_i_done

    # byte offset of row i: i * n_float
    movq %rax, %rcx
    imulq %r8, %rcx         # rcx = i * n_float

    # Loop over interior columns j = 1 .. n-2, step 2 (process 2 doubles per iter)
    movq $1, %rdx           # j = 1
    leaq -1(%r15), %r10     # r10 = n-1 (exclusive upper bound for j)

.L_j_loop:
    cmpq %r10, %rdx
    jge .L_j_done

    # byte offset of column j-1 (for loading left neighbour)
    leaq (%rcx,%rdx,8), %r11    # base + j*8
    subq $8, %r11               # offset for j-1

    # Load 4 doubles from row i-1 at columns j-1 .. j+2
    vmovupd (%r12,%r11), %xmm1          # src[i-1][j-1], src[i-1][j]
    vmovupd 16(%r12,%r11), %xmm2        # src[i-1][j+1], src[i-1][j+2]

    # Load 4 doubles from row i at columns j-1 .. j+2
    vmovupd (%r12,%r8,%r11), %xmm3      # src[i][j-1], src[i][j]
    vmovupd 16(%r12,%r8,%r11), %xmm4    # src[i][j+1], src[i][j+2]

    # Load 4 doubles from row i+1 at columns j-1 .. j+2
    leaq (%r8,%r8), %r11        # r11 = 2 * n_float (offset for i+1 row)
    vmovupd (%r12,%r11), %xmm5  # Wait: we need src[i+1][j-1..j+2]
    # Actually, row i+1 offset = (i+1)*n_float = i*n_float + n_float = rcx + r8
    # So address = r12 + rcx + r8 + (j-1)*8 = r12 + r8 + r11_orig
    # We have r11 currently = 2*n_float. Let's recompute carefully.
    # We'll keep r11 as the column offset (j-1)*8.
    # Row i-1: base = rcx - r8
    # Row i:   base = rcx
    # Row i+1: base = rcx + r8
    # So we can use rcx as row i base.
    # Let's reload r11 as column offset.
    leaq (%rcx,%rdx,8), %r11
    subq $8, %r11

    # Row i-1
    vmovupd (%r12,%r11), %xmm1          # i-1, j-1..j
    vmovupd 16(%r12,%r11), %xmm2        # i-1, j+1..j+2
    # Row i
    vmovupd (%r12,%rcx,%r11), %xmm3     # i, j-1..j
    vmovupd 16(%r12,%rcx,%r11), %xmm4   # i, j+1..j+2
    # Row i+1
    leaq (%rcx,%r8), %r9                # r9 = rcx + r8 (row i+1 base)
    vmovupd (%r12,%r9,%r11), %xmm5      # i+1, j-1..j
    vmovupd 16(%r12,%r9,%r11), %xmm6    # i+1, j+1..j+2

    # Now compute for two columns j and j+1.
    # For column j (index 0 in xmm3): center=xmm3[0], left=xmm3[1]? Wait.
    # xmm3 = [src[i][j-1], src[i][j]]
    # xmm4 = [src[i][j+1], src[i][j+2]]
    # So for output j: center = xmm3[1], left = xmm3[0], right = xmm4[0]
    # For output j+1: center = xmm4[0], left = xmm3[1], right = xmm4[1]
    # Up for j: xmm1[1], up for j+1: xmm2[0]
    # Down for j: xmm5[1], down for j+1: xmm6[0]

    # We'll construct vectors for the two outputs.
    # Let's use shuffles to align.
    # Centers for j, j+1: xmm3[1], xmm4[0]
    vshufpd $0b10, %xmm3, %xmm4, %xmm7   # xmm7 = [xmm3[1], xmm4[0]] = centers
    # Lefts: xmm3[0], xmm3[1]
    vshufpd $0b00, %xmm3, %xmm3, %xmm8   # xmm8 = [xmm3[0], xmm3[1]] = lefts
    # Rights: xmm4[0], xmm4[1]
    vmovapd %xmm4, %xmm9                  # xmm9 = rights = [xmm4[0], xmm4[1]]
    # Ups: xmm1[1], xmm2[0]
    vshufpd $0b10, %xmm1, %xmm2, %xmm10  # xmm10 = ups
    # Downs: xmm5[1], xmm6[0]
    vshufpd $0b10, %xmm5, %xmm6, %xmm11  # xmm11 = downs

    # Sum = centers + lefts + rights + ups + downs
    vaddpd %xmm8, %xmm7, %xmm7   # centers + lefts
    vaddpd %xmm9, %xmm7, %xmm7   # + rights
    vaddpd %xmm10, %xmm7, %xmm7  # + ups
    vaddpd %xmm11, %xmm7, %xmm7  # + downs

    # Multiply by 0.2
    vmulpd %xmm0, %xmm7, %xmm7

    # Store to dst (r13) at row i, columns j, j+1
    vmovupd %xmm7, (%r13,%rcx,%rdx,8)

    # Next j += 2
    addq $2, %rdx
    jmp .L_j_loop

.L_j_done:
    incq %rax
    jmp .L_i_loop

.L_i_done:
    # Swap src and dst for next iteration
    movq %r12, %rax
    movq %r13, %r12
    movq %rax, %r13

    decq %r14
    jnz .L_outer_loop

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %r11
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.LC0:
    .long 0x3E4CCCCD  # 0.2 as float, but we need double? vmovss loads float, vbroadcastsd broadcasts double.
    # Actually vmovss loads 32-bit, vbroadcastsd expects 64-bit in xmm.
    # Better: use .double 0.2 and vmovsd.
    # Let's fix: use .double and vmovsd.
    # But we already used vmovss. Change to:
    # .double 0.2
    # vmovsd .LC0(%rip), %xmm0
    # vbroadcastsd %xmm0, %xmm0
    # However, vbroadcastsd broadcasts a 64-bit value to all 64-bit lanes of ymm/xmm.
    # For xmm, it just duplicates the low 64 bits to high 64 bits.
    # So we can do vmovsd .LC0(%rip), %xmm0; vbroadcastsd %xmm0, %xmm0.
    # But we only have xmm0. Actually vmovsd loads 64-bit into low 64 bits of xmm0.
    # Then vbroadcastsd %xmm0, %xmm0 will copy low 64 to high 64.
    # So we need .double 0.2.

# Correction: replace .LC0 with double.
.section .rodata
.align 8
.LC0:
    .double 0.2

# Note: The above code has a bug in the load addresses for row i and i+1.
# We used (%r12,%rcx,%r11) but rcx is already the row offset i*n_float.
# And r11 is (j-1)*8. So address = r12 + rcx + r11. That's correct for row i.
# For row i-1: r12 + (rcx - r8) + r11. We didn't compute that.
# In the code we did:
#   vmovupd (%r12,%r11), %xmm1   -> this uses r12 + r11, missing rcx - r8.
#   vmovupd (%r12,%rcx,%r11), %xmm3 -> this is r12 + rcx + r11, correct for row i.
#   vmovupd (%r12,%r9,%r11), %xmm5 -> r9 = rcx + r8, so r12 + rcx + r8 + r11, correct for row i+1.
# But row i-1 is missing rcx - r8.
# Let's fix by computing base addresses for three rows.

# We'll rewrite the inner loop with correct addressing.
# Since the answer must be complete, I'll provide the corrected version below.
