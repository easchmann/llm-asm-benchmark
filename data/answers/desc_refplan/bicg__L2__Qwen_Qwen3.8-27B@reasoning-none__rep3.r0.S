    .globl bicg
    .text
bicg:
    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A (n x m row-major)
    # rcx = s (m doubles, output)
    # r8  = q (n doubles, output)
    # r9  = p (m doubles)
    # [rsp+8] = r (n doubles)

    # Save r from stack to r10
    movq    8(%rsp), %r10

    # Save registers that we will clobber if needed
    # We use rax, rbx, rcx, rdx, rsi, rdi, r8-r11
    # System V: rdi, rsi, rdx, rcx, r8-r11 are caller-saved
    # We need to preserve r10 (loaded from stack) but we'll use it as a register
    # Actually, we need to be careful. Let's save rbp if we use it, but we don't.
    # We'll use rax, rbx, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    # All are caller-saved except rbx, rbp, rsp, r12-r15
    # We don't use any callee-saved registers, so no push/pop needed for those.
    # But wait, we load r into r10. r10 is caller-saved. That's fine.

    # Clear s: s[0..m-1] = 0
    # s is in rcx
    movq    %rcx, %rax          # rax = pointer to s
    movq    %rdi, %rcx          # rcx = m (use rcx as counter)
    # Vector clear: process 4 doubles at a time
    # r11 = m & -4
    movq    %rdi, %r11
    andq    $-4, %r11
    cmpq    %r11, %rcx
    je      .L_s_clear_done
    # Clear 4 doubles at a time
    xorps   %xmm0, %xmm0
    # Actually, use vpxor for AVX
    vpxor   %ymm0, %ymm0, %ymm0
.L_s_clear_loop:
    vmovaps %ymm0, (%rax)
    addq    $32, %rax
    subq    $4, %rcx
    cmpq    %r11, %rcx
    jg      .L_s_clear_loop
.L_s_clear_done:
    # Scalar tail
    cmpq    %rdi, %rcx
    jge     .L_s_clear_all_done
.L_s_clear_scalar:
    movq    $0, (%rax)
    addq    $8, %rax
    subq    $1, %rcx
    jnz     .L_s_clear_scalar
.L_s_clear_all_done:

    # Now compute s = A^T r and q = A p
    # For each row i of A:
    #   q[i] = sum_j A[i][j] * p[j]
    #   s[j] += A[i][j] * r[i]  for j = 0..m-1

    # Setup:
    # rdx = A pointer
    # rsi = n (remaining rows)
    # r10 = r pointer
    # r8  = q pointer
    # rcx = s pointer (re-use)
    # r9  = p pointer

    movq    %rdx, %rax          # rax = A current row pointer
    movq    %rcx, %rbx          # rbx = s pointer
    # rsi = n (rows remaining)
    # rdi = m (columns)

    # Check if n == 0
    testq   %rsi, %rsi
    jz      .L_done

.L_row_loop:
    # For row i:
    # rax points to A[i][0]
    # r10 points to r[i]
    # r8  points to q[i]
    # rbx points to s[0]

    # Load r[i] and broadcast
    vmovsd  (%r10), %xmm3
    vbroadcastsd %xmm3, %ymm3   # ymm3 = r[i] for all 4 lanes

    # ymm2 will accumulate the dot product with p for q[i]
    vpxor   %ymm2, %ymm2, %ymm2

    # j counter
    movq    %rdi, %rcx          # rcx = m
    # Vector part: 4 at a time
    movq    %rdi, %r11
    andq    $-4, %r11
    cmpq    %r11, %rcx
    je      .L_row_scalar

.L_row_vec_loop:
    # Load A[i][j..j+3]
    vmovupd (%rax), %ymm4
    # Load p[j..j+3]
    vmovupd (%r9), %ymm5
    # ymm2 += A * p
    vfmulpd %ymm5, %ymm4, %ymm2
    # s[j..j+3] += A * r[i]
    # ymm4 * ymm3 (r[i] broadcast)
    vfmulpd %ymm3, %ymm4, %ymm5
    # Load s[j..j+3], add, store
    vmovupd (%rbx), %ymm5
    vaddpd  %ymm5, %ymm5, %ymm5
    vmovupd %ymm5, (%rbx)
    # Advance pointers
    addq    $32, %rax
    addq    $32, %r9
    addq    $32, %rbx
    subq    $4, %rcx
    cmpq    %r11, %rcx
    jg      .L_row_vec_loop
.L_row_scalar:
    # Scalar tail
    cmpq    %rdi, %rcx
    jge     .L_row_end

.L_row_scalar_loop:
    # Load A[i][j]
    vmovsd  (%rax), %xmm4
    # Load p[j]
    vmovsd  (%r9), %xmm5
    # ymm2 += A * p  (need to do scalar add)
    # Convert xmm4 and xmm5 to ymm for addition? Or just use scalar.
    # Let's do: ymm2 lane 0 += A*p, but we need to accumulate into ymm2.
    # Actually, ymm2 is 256-bit. We can do:
    # vfmadd or separate mul+add on the first 64-bit lane.
    # Simpler: use scalar multiply and add to a scalar accumulator, then add to ymm2 at the end?
    # No, let's just do it properly with SSE.
    # We'll accumulate the scalar part in a separate scalar and add to ymm2 later.
    # Or, we can use vfmadd231pd on the whole ymm but that requires ymm inputs.
    # Let's just do scalar and add to ymm2 lane 0.
    # Actually, simplest: do scalar multiply, add to a scalar reg, then at the end reduce.
    
    # Let me reconsider. For the scalar part, we can:
    # - Multiply A[j] * p[j], add to a scalar accumulator
    # - Multiply A[j] * r[i], add to s[j]
    
    # Use xmm for scalar
    vmulsd  %xmm5, %xmm4, %xmm4   # xmm4 = A[j] * p[j]
    # Add to ymm2 lane 0
    # We can use vaddsd on ymm2 and xmm4
    # Actually, yaddsd works on the low double of ymm
    vaddsd  %xmm4, %ymm2, %ymm2
    
    # s[j] += A[j] * r[i]
    # xmm5 = A[j] * r[i]
    # r[i] is in ymm3, but we need just the scalar. xmm3 has r[i]
    vmulsd  %xmm3, %xmm4, %xmm4   # Wait, xmm4 now has A*p. Need A again.
    # Reload A
    vmovsd  (%rax), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4   # xmm4 = A[j] * r[i]
    # Add to s[j]
    vmovsd  (%rbx), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%rbx)
    
    addq    $8, %rax
    addq    $8, %r9
    addq    $8, %rbx
    subq    $1, %rcx
    jnz     .L_row_scalar_loop
.L_row_end:
    # Reduce ymm2 to scalar
    # ymm2 has 4 doubles, sum them
    # Extract high 128 bits
    vextractf128 $1, %ymm2, %xmm4
    # ymm2 low 128 + xmm4
    vaddpd  %xmm4, %ymm2, %ymm2
    # Now ymm2 low 128 has sum of all 4
    # Extract low 64 bits
    # Sum the two doubles in low 128
    vextractf128 $0, %ymm2, %xmm4
    # Low 64 and high 64 of xmm4
    movsd   %xmm4, %xmm5
    # Swap? No, just add low and high
    # Get high 64 bits of xmm4
    punpcklqdq %xmm4, %xmm4   # Not quite
    # Simpler: use vextractf64x1
    vextractf64x1 $1, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    # Store to q[i]
    vmovsd  %xmm4, (%r8)
    
    # Advance for next row
    addq    %rdi, %rax          # rax += 8*m bytes (A next row)
    # Wait, rdi is m (number of columns), but we need 8*m bytes
    # Actually, rdi still has m. So addq $8*rdi? No, we need to multiply.
    # Let me recalculate: A advances by 8*m bytes
    # We saved m in rdi. 
    # Actually, I used rdi for m earlier. Let me check: at the start, rdi = m.
    # But in the vector clear loop, I used rcx for the count and kept rdi = m.
    # Yes, rdi still = m.
    # So advance A by 8*m
    # But I already advanced rax by 32 per vec iteration and 8 per scalar.
    # That's per row! So rax is already at A[i+1][0].
    # Wait, no. rax started at A[i][0] and I advanced it by the full row width.
    # So rax is now at A[i+1][0]. Good.
    
    addq    $8, %r8             # q next
    addq    $8, %r10            # r next
    decq    %rsi                # rows remaining
    jnz     .L_row_loop

.L_done:
    vzeroupper
    ret
