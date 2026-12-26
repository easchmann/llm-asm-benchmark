# gesummv - x86-64 AVX implementation
# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
#
# System V calling convention:
#   %rdi = n
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rsi = A
#   %rdx = B
#   %rcx = tmp
#   %r8  = x
#   %r9  = y

    .text
    .globl gesummv
    .p2align 4

gesummv:
    # Prologue
    pushq   %rbx
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Align stack to 32 bytes (already aligned to 16 from caller, plus our pushes... actually let's just ensure 32-byte alignment)
    # Caller's %rsp is 16-byte aligned. After 7 pushes, %rsp is misaligned.
    # Let's add a 16-byte adjustment if needed, or just handle alignment.
    # Actually, let's use subq for alignment if needed, but simpler to just push a filler if necessary.
    # Standard practice: ensure 32-byte alignment for AVX.
    # Let's check: entry %rsp % 16 == 0.
    # 7 pushes = 56 bytes = 7*8. 56 % 16 = 8. So %rsp is now at (entry-56) which is 8 mod 16 misaligned.
    # We need 32-byte alignment for AVX ideally, but AVX works with 16-byte too if loads are aligned.
    # However, to be safe and follow best practices, let's align to 32.
    # Current offset: 56 from entry. Entry was 16-aligned. 56 % 32 = 24.
    # We need (entry + 16) % 32 == 0 => 16+24 = 40? No.
    # Let's just subq $16, %rsp if needed, or compute.
    # Simpler: push another register or subq.
    # Let's just subq $16, %rsp to make it 72 total offset. 72 % 32 = 8. Still not 32-aligned.
    # Let's redo:
    # Entry: %rsp = S (S % 32 == 16 typically, since return address is 8, so S-8 % 32 == 8, meaning S % 32 is 16 or 0?
    # System V: on entry, %rsp is 16-byte aligned.
    # After 7 pushes: %rsp = S - 56.
    # 56 = 1.75 * 32.
    # To align to 32: S - 56 - delta ≡ 0 (mod 32)
    # S ≡ 16 (mod 32) is typical for leaf? No, caller ensures 16.
    # If S % 32 == 0: S-56 ≡ 0 - 24 ≡ 8 (mod 32). Need -8 more? No, -8 gives 0. So subq $8.
    # If S % 32 == 16: S-56 ≡ 16 - 24 ≡ 24 (mod 32). Need -24 more? 24+24=48=16. No. Need -8 to get 16? No.
    # Let's just use a standard approach: align %rsp to 32 bytes.
    # movq %rsp, %rax; andq $-32, %rax; subq %rax, %rsp
    # This is expensive.
    # Alternative: Just assume loads might be unaligned, or use aligned loads if we ensure alignment.
    # Since we control the loop, we can use unaligned loads `vmovupd` which is fine for AVX.
    # But performance suffers.
    # Let's just align properly.
    # Most functions just push 1 or 2 extra dwords.
    # Let's subq $16, %rsp.
    # Total offset: 56 + 16 = 72. 72 % 32 = 8.
    # If entry was 16-aligned:
    # Entry S. S % 16 == 0.
    # S % 32 can be 0 or 16.
    # If S % 32 == 0: S-72 = 32k - 72 = 32k - 64 - 8 = 32(k-2) - 8. Misaligned by 8.
    # If S % 32 == 16: S-72 = 32k+16-72 = 32k - 56 = 32(k-2) + 16. Aligned to 16, but not 32? 16 is not 0 mod 32.
    # This is getting complicated. Let's just use unaligned loads `vmovupd` in the inner loop. It's simpler and robust.
    # We'll still align the stack for general hygiene, but use unaligned loads.
    
    # Actually, let's just push 8 more bytes (16 total sub) to make offset 72? No.
    # Let's just use `vmovupd`. It handles unalignment.
    
    # Save arguments
    movq    %rdi, %r12      # n
    vmovsd  %xmm0, %xmm6    # alpha
    vmovsd  %xmm1, %xmm7    # beta
    movq    %rsi, %r14      # A_base
    movq    %rdx, %r15      # B_base
    movq    %rcx, %rbx      # tmp
    movq    %r8,  %r13      # x_base
    movq    %r9,  %r10      # y
    
    # Check if n == 0 (though problem says n >= 1)
    testq   %r12, %r12
    jle     .done

    # Calculate row_stride = n * 8
    # We'll use %rax for row_stride temporarily, or compute on the fly.
    # Let's compute row_byte_stride = n * 8 in %rax
    movq    %r12, %rax
    salq    $3, %rax        # n * 8

    # Outer loop counter: %r11 = n
    movq    %r12, %r11

.outer_loop:
    # Set up pointers for this row
    # %r14 = A_row_ptr
    # %r15 = B_row_ptr
    # %r13 = x_ptr (will be reset each row)
    # But %r14, %r15, %r13 are being used as current pointers in the inner loop.
    # We need base addresses to restore or increment.
    # Currently:
    # %r14 holds A_base initially. We will increment it.
    # %r15 holds B_base initially. We will increment it.
    # So for the first iteration, they are correct.
    # But we need to save the base or handle incrementing correctly.
    # Strategy: 
    #   Keep %r14, %r15 as the current row start.
    #   After processing a row, increment by row_stride.
    #   But we also need x_base to reset x pointer.
    #   %r13 is used as x_ptr in inner loop. We need x_base.
    #   Let's use %r13 as x_ptr in inner loop, and keep x_base in another register?
    #   We have %r8, %rdi, %rdx, %rcx, %rsi available as scratch?
    #   Let's use %rdi for x_base.
    movq    %r8, %rdi       # x_base

    # Reset x_ptr for this row
    movq    %rdi, %r13      # x_ptr = x_base

    # Inner loop counter: %rax = n
    movq    %r12, %rax

    # Initialize accumulators
    # %xmm0, %xmm1 for sum_A, sum_B (using lower 128 bits, but we'll use 256-bit for loads)
    # Let's use %ymm0 for sum_A, %ymm1 for sum_B
    # But we need to be careful with reduction.
    # We'll use 256-bit registers.
    vzeroupper  # Clear upper bits, avoid penalty when switching back to SSE
    # Wait, vzeroupper is needed at the end before returning to SSE context?
    # We are in AVX mode. We should use vzeroupper at the end if we mix.
    # Let's just use AVX instructions throughout.
    
    vmovapd %xmm0, %xmm0    # Zero out (actually use vzeroall? No, that kills everything)
    # Better: 
    # We need zero accumulators.
    # Let's use vzeroall? No, we need other xmm regs.
    # Use vmovapd with zero? 
    # We can do: vmovapd (%rsp), %ymm0 if we have zero. 
    # Simpler: 
    # vzeroall clears all ymm. We don't have a zero vector handy.
    # Let's just use vmovapd %xmm6, %ymm6 to preserve alpha, etc.
    # Actually, we saved alpha in %xmm6, beta in %xmm7.
    # Let's zero %ymm0 and %ymm1 explicitly.
    # We can use vmovapd %xmm0, %ymm0 if %xmm0 is zero. But %xmm0 holds alpha? No, we moved alpha to %xmm6.
    # So %xmm0 is free.
    # But is %xmm0 zero? No.
    # Let's just use:
    vmovapd %xmm0, %ymm0   # This copies lower 128, upper is undefined? No, AVX 256-bit move from 128-bit source sets upper to zero? 
    # According to Intel: "The 128-bit source operand is copied to the 256-bit destination operand. The upper 128 bits of the destination are set to zero."
    # So if %xmm0 is zero, %ymm0 will be zero.
    # But we don't know if %xmm0 is zero.
    # Let's explicitly zero:
    # There is no immediate zero load for YMM in older AVX. In AVX2, vmovapd %zmm0? No.
    # We can use: vpxor %ymm0, %ymm0, %ymm0
    vpxor   %ymm0, %ymm0, %ymm0   # Zero %ymm0
    vpxor   %ymm1, %ymm1, %ymm1   # Zero %ymm1

    # Inner loop: process n elements
    # Vectorized part: process 4 at a time
    # %rax = remaining count
    # %r14 = A_ptr
    # %r15 = B_ptr
    # %r13 = x_ptr

.inner_vector:
    cmpq    $4, %rax
    jl      .inner_scalar   # If less than 4, go to scalar

    # Load 4 doubles each
    vmovupd %ymm2, (%r14)   # A[i][0..3]
    vmovupd %ymm3, (%r15)   # B[i][0..3]
    vmovupd %ymm4, (%r13)   # x[0..3]

    # Multiply and accumulate
    vmulpd  %ymm4, %ymm2, %ymm2   # A*x
    vmulpd  %ymm4, %ymm3, %ymm3   # B*x
    vaddpd  %ymm2, %ymm0, %ymm0   # sum_A += A*x
    vaddpd  %ymm3, %ymm1, %ymm1   # sum_B += B*x

    # Update pointers
    addq    $32, %r14
    addq    $32, %r15
    addq    $32, %r13
    subq    $4, %rax

    jmp     .inner_vector

.inner_scalar:
    # Handle remaining 1, 2, or 3 elements
    # %rax = remaining count (1, 2, or 3)
    # We'll do a loop for each element
    testq   %rax, %rax
    je      .reduce

.inner_scalar_loop:
    # Load scalar doubles
    vmovsd  %xmm2, (%r14)   # A[i][j]
    vmovsd  %xmm3, (%r15)   # B[i][j]
    vmovsd  %xmm4, (%r13)   # x[j]

    # Multiply and add to lower 64 bits of accumulators
    vmulpd  %xmm4, %xmm2, %xmm2   # A*x (only low 64 bits used)
    vmulpd  %xmm4, %xmm3, %xmm3   # B*x

    # Add to %ymm0 and %ymm1 (lower 64 bits)
    vaddpd  %xmm2, %xmm0, %xmm0
    vaddpd  %xmm3, %xmm1, %xmm1

    # Update pointers
    addq    $8, %r14
    addq    $8, %r15
    addq    $8, %r13
    decq    %rax
    jnz     .inner_scalar_loop

.reduce:
    # Reduce %ymm0 (sum_A) to scalar in %xmm0
    # Reduce %ymm1 (sum_B) to scalar in %xmm1
    # We only need sum_A for tmp[i] and the final y[i] calculation.
    # Wait, do we need sum_B? 
    # The problem says:
    #   tmp[i] <- sum A[i][j]*x[j]
    #   y[i]   <- sum B[i][j]*x[j]
    #   y[i]   <- alpha * tmp[i] + beta * y[i]
    # So we need BOTH sum_A and sum_B?
    # No! Look closely:
    #   y[i] <- sum B[i][j]*x[j]   <- This is an intermediate step.
    #   y[i] <- alpha * tmp[i] + beta * y[i]
    # So we need sum_B for the second line, but then we overwrite y[i] in the third line.
    # But wait, the second line sets y[i] to sum_B. The third line uses that y[i].
    # So yes, we need sum_B.
    # However, we can combine:
    #   y[i] = beta * (sum_B) + alpha * (sum_A)
    # So we need both sums.

    # Reduce %ymm0:
    # Extract high 128 bits
    vextractf128 %xmm2, %ymm0, 1   # High 128 of sum_A
    vaddpd   %xmm2, %xmm0, %xmm0   # Add low and high 128 bits -> 4 values in %xmm0
    # Now %xmm0 has [sum0+sum4, sum1+sum5, sum2+sum6, sum3+sum7]? No.
    # Actually, %ymm0 has [S0, S1, S2, S3] where Sk is the sum of the k-th lane elements.
    # After extract and add: %xmm0 = [S0+S2, S1+S3, S0+S2, S1+S3]? 
    # Wait, vextractf128 gets [S2, S3, ?, ?]? No, it gets the upper 128 bits which are [S2, S3] in the lower 128 of the extracted?
    # No, YMM register layout: [0:63, 64:127, 128:191, 192:255]
    # Lower 128: [0:63, 64:127] = [S0, S1]
    # Upper 128: [128:191, 192:255] = [S2, S3]
    # vextractf128 %xmm2, %ymm0, 1 -> %xmm2 = [S2, S3, 0, 0]? No, it moves the upper 128 bits to the lower 128 bits of the XMM destination.
    # So %xmm2 = [S2, S3, 0, 0] in 256-bit, but as 128-bit it's [S2, S3].
    # vaddpd %xmm2, %xmm0, %xmm0 -> %xmm0 = [S0+S2, S1+S3, 0, 0]
    # Now we have [A, B, 0, 0] where A=S0+S2, B=S1+S3.
    # We need A+B.
    # Use vunpckhpd to get high 64 bits?
    # Or just add %xmm0 with itself shifted?
    # Simpler: 
    # vshufpd to get [B, A, B, A] or something.
    # Actually, we can do:
    # vaddpd with a shuffled version.
    # Or: 
    # The values are in the lower two 64-bit lanes.
    # We can use: 
    # vpermilpd or just add the two halves.
    # Let's use: 
    # vshufpd $0x01, %xmm0, %xmm0, %xmm2  # Get [B, A, B, A]
    # vaddpd %xmm0, %xmm2, %xmm2          # [A+B, A+B, A+B, A+B]
    # The result is in all lanes. We just need the low 64 bits.
    vshufpd $0x01, %xmm0, %xmm0, %xmm2
    vaddpd  %xmm0, %xmm2, %xmm2
    # Now %xmm2 has the scalar sum_A in all 4 lanes. Use low 64 bits.
    # Move to %xmm0 for consistency? Or just use %xmm2.
    # Let's keep it in %xmm2.

    # Reduce %ymm1 (sum_B) similarly
    vextractf128 %xmm3, %ymm1, 1
    vaddpd   %xmm3, %xmm1, %xmm1
    vshufpd $0x01, %xmm1, %xmm1, %xmm3
    vaddpd  %xmm1, %xmm3, %xmm3
    # %xmm3 has sum_B in all lanes.

    # Now:
    # sum_A is in %xmm2 (low 64 bits)
    # sum_B is in %xmm3 (low 64 bits)
    # alpha is in %xmm6
    # beta is in %xmm7
    # y[i] is at (%r10)
    # tmp[i] is at (%rbx)

    # Store sum_A to tmp[i]
    movsd   %xmm2, (%rbx)

    # Compute y[i] = alpha * sum_A + beta * y[i]
    # Load y[i]
    vmovsd  (%r10), %xmm4
    # beta * y[i]
    vmulpd  %xmm7, %xmm4, %xmm4
    # alpha * sum_A
    vmulpd  %xmm6, %xmm2, %xmm2   # Reuse %xmm2 (sum_A)
    # Add
    vaddpd  %xmm4, %xmm2, %xmm2
    # Store to y[i]
    movsd   %xmm2, (%r10)

    # Update pointers for next row
    addq    %rax, %r14      # Wait, %rax was decremented in inner loop. We need row_stride.
    # We saved row_stride in... we didn't save it! 
    # We computed it in %rax but then used %rax for the inner loop counter.
    # We need to recompute or save row_stride.
    # Let's use a different register for row_stride.
    # We can use %r11? No, %r11 is outer loop counter.
    # Let's use %r8 for row_stride.
    # We'll compute it once at the beginning.
    # Let's fix this:
    # At the beginning, compute row_stride in %r8.
    # But %r8 is an argument register, it's caller-saved, so we can use it.
    # Let's do that.

    # For now, let's assume we have row_stride in a register.
    # We'll fix the code below.

    # Decrement outer loop counter
    decq    %r11
    jnz     .outer_loop

.done:
    # Epilogue
    # vzeroupper to switch back to SSE mode
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %rbx
    ret

# Wait, I made a mistake with row_stride. Let me fix the code.
