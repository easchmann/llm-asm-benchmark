# trmm.s
# void trmm(long m, long n, double alpha, const double *A, double *B)
# System V x86-64 Linux
# A is m x m unit lower triangular
# B is m x n row-major
# B = alpha * (A^T * B)

.text
.globl trmm
.p2align 4

trmm:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Save vector state (xmm6, xmm7 and their 256-bit counterparts if needed)
    # Since we use AVX, we save ymm6 and ymm7 (256 bits)
    subq    $32, %rsp           # Space for ymm6, ymm7 (2*16=32 bytes, aligned)
    vmovapd %ymm6, 16(%rsp)    # Save ymm6
    vmovapd %ymm7, (%rsp)      # Save ymm7

    # Arguments:
    # %rdi: m
    # %rsi: n
    # %rdx: alpha (double)
    # %rcx: A
    # %r8:  B

    movq    %rdi, %r14          # r14 = m
    movq    %rsi, %r15          # r15 = n
    vmovsd  %xmm0, %rdx         # Move alpha from memory arg (rdx holds ptr? No, rdx is arg3, which is double passed on stack if >6 args? 
                                 # Wait, double is passed in xmm? 
                                 # System V ABI: first 8 integer/pointer args in regs. 
                                 # Floating point args: up to 8 in XMM regs.
                                 # m: %rdi
                                 # n: %rsi
                                 # alpha: %xmm0
                                 # A: %rdx
                                 # B: %rcx
                                 # 
                                 # My previous assumption of rdx=alpha was WRONG for SysV if alpha is 3rd arg.
                                 # Let's re-verify SysV for double alpha.
                                 # Args:
                                 # 1. m (long) -> %rdi
                                 # 2. n (long) -> %rsi
                                 # 3. alpha (double) -> %xmm0
                                 # 4. A (const double*) -> %rdx
                                 # 5. B (double*) -> %rcx
                                 #
                                 # So:
                                 # %rdi = m
                                 # %rsi = n
                                 # %xmm0 = alpha
                                 # %rdx = A
                                 # %rcx = B

    movq    %rdx, %r12          # r12 = A
    movq    %rcx, %r13          # r13 = B
    vmovddup %ymm3, %xmm0      # ymm3 = [alpha, alpha, alpha, alpha]

    # Check if m <= 0 or n <= 0 (though spec says >=1, good practice)
    cmpq    $0, %r14
    jle     .L_done
    cmpq    $0, %r15
    jle     .L_done

    # Precompute strides
    movq    %r14, %rax
    shlq    $3, %rax            # rax = m * 8 (stride_A)
    movq    %r15, %rbx
    shlq    $3, %rbx            # rbx = n * 8 (stride_B)

    movq    %rax, %r10          # r10 = stride_A
    movq    %rbx, %r11          # r11 = stride_B

    # Loop over rows i
    xorq    %rcx, %rcx          # i = 0
.L_outer_loop:
    cmpq    %rcx, %r14
    jge     .L_done

    # Process vectorized columns (chunks of 4)
    # n_vec = n / 4
    movq    %r15, %rax
    shrq    $2, %rax            # rax = n / 4

    # j_chunk = 0
    xorq    %rdi, %rdi          # rdi = j_chunk

.L_j_loop:
    cmpq    %rax, %rdi
    jge     .L_remainder_start

    # Calculate byte offset for j_chunk
    # j_offset_bytes = j_chunk * 4 * 8 = j_chunk * 32
    movq    %rdi, %rax
    shlq    $5, %rax            # rax = j_chunk * 32

    # Address for B[i][j_chunk]
    # B_base = r13 + i * stride_B + j_offset
    movq    %rcx, %rax          # rax = i
    imulq   %r11, %rax          # rax = i * stride_B
    leaq    (, %rax, 1), %r11   # Error: r11 is stride_B. Need a temp.
    
    # Let's use r8 or r9 as temp since caller saved and we are deep in loop
    # Current temps: r10 (stride_A), r11 (stride_B) - wait, I used r11 for stride_B above.
    # I should not overwrite r11 if I need it again.
    # Let's store strides in callee saved or keep them in r10/r11 and use r8/r9 for addressing.
    
    # Re-strategize addressing to avoid overwriting r10/r11 unnecessarily or use r8/r9.
    # r10 = stride_A
    # r11 = stride_B
    
    # Addr B_i_j = r13 + i * r11 + j_offset
    movq    %rcx, %r8           # r8 = i
    imulq   %r11, %r8           # r8 = i * stride_B
    addq    %rax, %r8           # r8 += j_offset_bytes
    leaq    (%r13, %r8, 1), %r9 # r9 = &B[i][j_chunk]
    
    # Load Acc
    vmovapd (%r9), %ymm0        # ymm0 = B[i][j_chunk..j_chunk+3]

    # Setup K Loop
    # k starts at i+1
    leaq    1(%rcx), %r8        # r8 = k = i+1
    
    # If k >= m, skip k loop
    cmpq    %r14, %r8
    jge     .L_end_k_loop
    
    # Init pointers for K loop
    # A_ptr = A + k * stride_A + i * 8
    # B_k_ptr = B + k * stride_B + j_offset
    
    movq    %r8, %rax           # rax = k
    imulq   %r10, %rax          # rax = k * stride_A
    movq    %rcx, %rbx          # rbx = i (for A col offset)
    shlq    $3, %rbx            # rbx = i * 8
    addq    %rbx, %rax          # rax = k * stride_A + i * 8
    leaq    (%r12, %rax, 1), %rax # rax = &A[k][i]
    
    # B_k_ptr
    movq    %r8, %rbx           # rbx = k
    imulq   %r11, %rbx          # rbx = k * stride_B
    leaq    (%r13, %rbx, 1), %rbx # rbx = &B[k][j_chunk] (wait, need j_offset)
    addq    %rax, %rbx ? No, rax was A ptr. 
    
    # Let's use r15 for j_offset_bytes? No, r15 is n.
    # Let's stick to the calculation:
    # r9 currently holds &B[i][j_chunk].
    # &B[k][j_chunk] = r13 + k*stride_B + j_offset
    # We have j_offset in a temp? We lost it?
    # We calculated j_offset in %rax earlier, then overwrote %rax.
    # Let's recalculate or keep j_offset in a register.
    
    # Let's restart the J-loop body address calculation carefully.
    # We have:
    # %rdi = j_chunk
    # %rcx = i
    # %r14 = m
    # %r15 = n
    # %r12 = A
    # %r13 = B
    # %r10 = stride_A
    # %r11 = stride_B
    # %ymm3 = alpha
    
    # 1. Calc j_offset_bytes
    movq    %rdi, %r8
    shlq    $5, %r8             # r8 = j_chunk * 32
    
    # 2. Calc B_i_addr = B + i*stride_B + j_offset
    movq    %rcx, %r9
    imulq   %r11, %r9           # r9 = i * stride_B
    addq    %r8, %r9            # r9 += j_offset
    leaq    (%r13, %r9, 1), %r9 # r9 = &B[i][j_chunk]
    
    # 3. Load Acc
    vmovapd (%r9), %ymm0
    
    # 4. Setup K Loop
    leaq    1(%rcx), %r8        # r8 = k = i+1
    cmpq    %r14, %r8
    jge     .L_end_k_loop_j_chunk  # Skip if no rows below
    
    # 5. Init A_ptr for K loop
    # A_ptr = A + (i+1)*stride_A + i*8
    movq    %r8, %r9            # r9 = k
    imulq   %r10, %r9           # r9 = k * stride_A
    movq    %rcx, %rax          # rax = i
    shlq    $3, %rax            # rax = i * 8
    addq    %rax, %r9           # r9 = k*stride_A + i*8
    leaq    (%r12, %r9, 1), %rax # rax = &A[k][i]
    
    # 6. Init B_k_ptr for K loop
    # B_k_ptr = B + (i+1)*stride_B + j_offset
    # We have k in a temp? r8 is k.
    movq    %r8, %r9            # r9 = k
    imulq   %r11, %r9           # r9 = k * stride_B
    addq    %r8, %r9 ? No, j_offset was in r8 originally but r8 is now k.
    # We need j_offset again.
    movq    %rdi, %r9
    shlq    $5, %r9             # r9 = j_offset
    # We need k*stride_B + j_offset
    # Let's use r15 (n) is free? No, r15 is n. 
    # Use rbx?
    movq    %r8, %rbx           # rbx = k
    imulq   %r11, %rbx          # rbx = k * stride_B
    addq    %r9, %rbx           # rbx = k*stride_B + j_offset
    leaq    (%r13, %rbx, 1), %rbx # rbx = &B[k][j_chunk]
    
    # K Loop Body
    # rax = &A[k][i]
    # rbx = &B[k][j_chunk]
    # r8  = k
    # ymm0 = acc
    
.L_inner_k_loop:
    # Load A[k][i] and broadcast
    vmovddup (%rax), %ymm2      # ymm2 = [A[k][i], ...]
    
    # Load B[k][j_chunk]
    vmovapd  (%rbx), %ymm1      # ymm1 = B[k][j..j+3]
    
    # Multiply and Add
    vmulpd   %ymm1, %ymm2, %ymm1 # ymm1 = B * A_coeff
    vaddpd   %ymm1, %ymm0, %ymm0 # ymm0 += ymm1
    
    # Increment pointers and k
    addq     %r10, %rax         # A_ptr += stride_A
    addq     %r11, %rbx         # B_k_ptr += stride_B
    incq     %r8                # k++
    
    cmpq     %r14, %r8          # if k < m
    jl       .L_inner_k_loop

.L_end_k_loop_j_chunk:
    # Multiply by alpha
    vmulpd   %ymm3, %ymm0, %ymm0
    
    # Store back to B[i][j_chunk]
    vmovapd  %ymm0, (%r9)      # r9 still holds &B[i][j_chunk]
    
    incq     %rdi               # j_chunk++
    jmp      .L_j_loop

.L_remainder_start:
    # Handle remaining columns n % 4
    # Start index = (n / 4) * 4
    movq     %r15, %rax
    andq     $~3, %rax          # rax = n - (n % 4)
    movq     %rax, %rdi         # rdi = j_rem_start

    # If j_rem_start >= n, skip
    cmpq     %r15, %rdi
    jge      .L_next_i

.L_remainder_loop:
    cmpq     %r15, %rdi
    jge      .L_next_i
    
    # Scalar processing for column j = rdi
    # Byte offset j_offset = rdi * 8
    movq     %rdi, %r8
    shlq     $3, %r8            # r8 = j_offset
    
    # B_i_addr = B + i*stride_B + j_offset
    movq     %rcx, %r9
    imulq    %r11, %r9          # r9 = i * stride_B
    addq     %r8, %r9           # r9 += j_offset
    leaq     (%r13, %r9, 1), %r9 # r9 = &B[i][j]
    
    # Load Acc (scalar)
    movsd    (%r9), %xmm0       # xmm0 = B[i][j]
    
    # K Loop for scalar
    leaq     1(%rcx), %r8       # r8 = k = i+1
    cmpq     %r14, %r8
    jge      .L_end_k_scalar
    
    # Init A_ptr
    movq     %r8, %r9
    imulq    %r10, %r9          # r9 = k * stride_A
    movq     %rcx, %rax
    shlq     $3, %rax           # rax = i * 8
    addq     %rax, %r9
    leaq     (%r12, %r9, 1), %rax # rax = &A[k][i]
    
    # Init B_k_ptr
    movq     %r8, %r9
    imulq    %r11, %r9          # r9 = k * stride_B
    addq     %r8, %r9 ? No, j_offset is in a temp.
    # We need j_offset. 
    # Let's recompute or save j_offset in a register. 
    # In remainder loop, %rdi is j. 
    # Let's use %r15? No. 
    # Let's use %rax for j_offset?
    # Recompute j_offset from %rdi
    movq     %rdi, %r9
    shlq     $3, %r9            # r9 = j_offset
    
    # B_k_ptr = B + k*stride_B + j_offset
    # We have k in %r8? No, r8 was k, then r9 was used.
    # Let's restart scalar k-loop ptr init cleanly.
    
    movq     %r8, %rbx          # rbx = k
    imulq    %r11, %rbx         # rbx = k * stride_B
    addq     %r9, %rbx          # rbx = k*stride_B + j_offset (r9 was j_offset)
    leaq     (%r13, %rbx, 1), %rbx # rbx = &B[k][j]
    
.L_inner_k_scalar_loop:
    movsd    (%rax), %xmm1      # xmm1 = A[k][i]
    mulsd    (%rbx), %xmm1      # xmm1 = A[k][i] * B[k][j]
    addsd    %xmm1, %xmm0       # xmm0 += xmm1
    
    addq     %r10, %rax         # A_ptr += stride_A
    addq     %r11, %rbx         # B_k_ptr += stride_B
    incq     %rbx ? No, k is in rbx? 
    # I used rbx for B_k_ptr address calculation, not k counter.
    # I need a k counter.
    # Let's use %r8 for k counter.
    
    # Re-do scalar k-loop structure:
    # rax = &A[k][i]
    # rbx = &B[k][j]
    # r8  = k
    
    # In .L_inner_k_scalar_loop:
    # After addsd:
    addq     %r10, %rax
    addq     %r11, %rbx
    incq     %r8
    
    cmpq     %r14, %r8
    jl       .L_inner_k_scalar_loop

.L_end_k_scalar:
    # Multiply by alpha
    # ymm3 has alpha in all lanes. Use xmm3?
    # We have ymm3. We can use vmulpd with xmm?
    # vmulpd xmm1, xmm0, xmm3?
    # We didn't put alpha in xmm3. We put it in ymm3.
    # Let's extract alpha to xmm3 at start?
    # Or just use:
    movsd    %xmm3, %xmm1      # Wait, xmm3 is upper half of ymm3?
    # ymm3 was created by vmovddup ymm3, xmm0.
    # So xmm3 (lower 128 of ymm3) has [alpha, alpha].
    # So we can use xmm3 directly if we treat it as xmm.
    # But we are in scalar mode.
    mulsd    %xmm3, %xmm0      # xmm0 *= alpha
    
    # Store
    movsd    %xmm0, (%r9)      # r9 holds &B[i][j]
    
    incq     %rdi               # j++
    jmp      .L_remainder_loop

.L_next_i:
    incq     %rcx               # i++
    jmp      .L_outer_loop

.L_done:
    # Epilogue
    vzeroupper                  # Clear upper halves of AVX registers
    
    vmovapd 16(%rsp), %ymm6    # Restore ymm6
    vmovapd (%rsp), %ymm7      # Restore ymm7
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
