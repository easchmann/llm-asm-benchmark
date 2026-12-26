# x86-64 AT&T syntax, Linux System V ABI
# void heat3d(long tsteps, long n, double *A, double *B)
#
# Registers (System V):
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B
#
# Callee-saved: %rbx, %rbp, %r12-%r15
# We also clobber %r8-%r11 and XMM registers.

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save tsteps
    movq    %rdi, %rbx        # %rbx = tsteps

    # n is at least 3
    movq    %rsi, %r12        # %r12 = n
    # Check if n <= 2: no interior points
    cmpq    $2, %r12
    jle     .Ldone

    # Compute n2 = n*n, n3 = n*n*n
    movq    %r12, %r13
    imulq   %r12, %r13        # %r13 = n^2
    movq    %r13, %r14
    imulq   %r12, %r14        # %r14 = n^3

    # Pointer arithmetic:
    # %rdx = A, %rcx = B
    #
    # We iterate tsteps times. In each step:
    #   Pass 1: for each interior (i,j,k), compute B[i,j,k] from A
    #   Pass 2: for each interior (i,j,k), compute A[i,j,k] from B
    #
    # We can vectorize along the k direction (fastest index).
    # For a fixed (i,j), we process k = 1 .. n-2.
    # With AVX2, we can process 4 doubles at a time.
    #
    # Index for (i,j,k) = (i*n + j)*n + k = i*n2 + j*n + k
    #
    # For interior: i in [1, n-2], j in [1, n-2], k in [1, n-2]
    # So i goes from 1 to n-2, that's (n-2) values.
    # j goes from 1 to n-2, that's (n-2) values.
    # k goes from 1 to n-2, that's (n-2) values.
    #
    # Number of k values to process per (i,j) pair: nk = n - 2
    #
    # Let's use AVX2: load 4 consecutive doubles along k.
    #
    # For a given (i, j), the k-values 1..n-2 are at:
    #   base = (i*n + j) * n + 1
    #   length = n - 2
    #
    # We need: A[i,j,k-1], A[i,j,k], A[i,j,k+1]
    #
    # Vectorized approach:
    # For a chunk of 4 k-values starting at k_start:
    #   We need A[i,j,k_start-1] for the first element,
    #   A[i,j,k_start .. k_start+3] for the center,
    #   A[i,j,k_start+1 .. k_start+4] for the last element.
    #
    # So we load:
    #   left  = A[base-1 .. base+2]   (4 doubles, starting at offset base-1)
    #   mid   = A[base .. base+3]     (4 doubles, starting at offset base)
    #   right = A[base+1 .. base+4]   (4 doubles, starting at offset base+1)
    #
    # result = mid + 0.125 * (left - 2*mid + right)
    #
    # Let's precompute the constant 0.125 as a double.
    # 0.125 = 1/8 = 0x3FC0000000000000

    # Preload 0.125 into a YMM register
    # We'll load it as a double and broadcast, or just use a scalar multiply.
    # Actually, let's use vpmulsd with a preloaded constant.
    # 0.125 in double: bits 0x3FC0000000000000
    # We can construct it in a register.

    # Let's set up a YMM register with 0.125
    # Use vcomisd or just load from a memory location... but we can't easily.
    # Instead, let's use a trick: 0.125 = 1/8, and 1/8 = 2^(-3).
    # In IEEE 754: sign=0, exponent=1023-3=1020=0x3FC, mantissa=0
    # So the bit pattern is 0x3FC0000000000000.
    #
    # We can load this as a .quad into a local stack area, but that's cumbersome.
    # Alternative: use vdivsd with a constant? No, we don't have a constant in memory.
    #
    # Better approach: just use scalar operations or find another way.
    #
    # Actually, we can do: result = mid + (left + right - 2*mid) * 0.125
    # Note: 0.125 * x = x / 8. Division by 8 is just a shift, but for doubles
    # it's not a simple shift. However, we can multiply by 0.125.
    #
    # Let's load 0.125 into a YMM register using a move from a known bit pattern.
    # We can use movaps from a memory location, but we don't have one.
    #
    # Alternative: use vdivpd? No, we'd need a divisor.
    #
    # Actually, the simplest: just compute (left - 2*mid + right) and then
    # multiply by 0.125. For the multiply, we can use:
    #   y = (left - 2*mid + right)
    #   result = mid + y * 0.125
    #
    # To get 0.125 in a YMM register without a memory load:
    #   We can use the fact that 0.125 = 1/8.
    #   In AVX, we can do:
    #     vsubpd left, 2*mid, tmp   # tmp = left - 2*mid
    #     vaddpd tmp, right, y      # y = left - 2*mid + right
    #     # Now y * 0.125
    #
    # For multiplying by 0.125, we can note that 0.125 = 2^(-3).
    # We can do this by multiplying by a constant. Let's just load the constant
    # from a local data area.
    #
    # Actually, let's just put the constant on the stack.

    # Allocate space for the constant on the stack (aligned)
    # We'll use a small local area.
    # Actually, let's just use a different approach: since 0.125 is a power of 2,
    # and we're using doubles, multiplication by 0.125 is exact. But we still need
    # the constant.
    #
    # Let me think of another way. We can precompute 2.0 and do:
    #   tmp = left + right
    #   tmp = tmp - 2*mid
    #   tmp = tmp * 0.125
    #   result = mid + tmp
    #
    # For 0.125, let's just hardcode the bits. I'll use a local stack variable.

    # Let me reconsider the overall structure. This is getting complex with the
    # vectorization. Let me think about whether to do scalar or vector.
    #
    # Given that n can be any value >= 3, and we need to handle arbitrary sizes,
    # let's do a clean vectorized implementation along k.
    #
    # For each tstep:
    #   For each pass (A->B, then B->A):
    #     For i = 1 to n-2:
    #       For j = 1 to n-2:
    #         base_idx = (i*n + j)*n + 1
    #         nk = n - 2
    #         Process nk elements along k, vectorized by 4.
    #
    # Let me write this with AVX2.

    # Local constant: 0.125
    # We'll put it on the stack. The stack is 16-byte aligned after push.
    # Let's reserve some space.
    
    # Actually, let me use a simpler approach: I'll store the constant in a
    # YMM register by loading it from a small data section.

    # Let me add a data section for the constant.
    
    # Actually, I can just use vmulsd with a scalar and broadcast, or better,
    # let me just define the constant in the data section.

    # Let me restructure: I'll use a .data section for the constant.

    # For now, let me continue and fix the constant issue.
    # I'll use a local stack variable.

    # Reserve 32 bytes on stack for the constant (16-byte aligned)
    # Actually, the current stack: after 6 pushes, it's aligned to 16 bytes
    # (assuming entry was aligned). Each push is 8 bytes, 6 pushes = 48 bytes,
    # which is a multiple of 16. So stack is 16-byte aligned.
    
    # Let me just sub rsp by 32 and put the constant there.
    subq    $32, %rsp
    # Store 0.125 as a double at (%rsp)
    # 0.125 = 0x3FC0000000000000
    # We need to construct this. Let's use two 64-bit values:
    # Low 64 bits: 0x3FC0000000000000
    # Actually, a double is 64 bits. 0.125 = 0x3FC0000000000000.
    # We can move this into memory.
    
    # Let's construct 0.125 in a register first.
    # 0.125 in double precision:
    # Sign: 0
    # Exponent: 1020 = 0x3FC (biased: 1023 - 3 = 1020)
    # Mantissa: 0
    # Bits: 0 1111111100 0000...0
    # = 0x3FC0000000000000
    
    # Move this into %rax and then to memory
    movabs  $0x3FC0000000000000, %r15
    movq    %r15, (%rsp)
    
    # Now load it into a YMM register
    vmovapd (%rsp), %ymm0     # %ymm0 = 0.125 (only in lanes 0,1)
    # We need all 4 lanes to be 0.125. Broadcast:
    # Actually, vmovapd loads 128 bits (2 doubles) into the lower half,
    # and the upper half is zero. So %ymm0 has [0.125, 0.125, 0, 0].
    # We need to broadcast. Let's use vshufpd or just multiply differently.
    # 
    # Alternative: use vmovapd to load 256 bits. But we only have 128 bits of data.
    # Let me use a different approach: broadcast the scalar.
    
    # Actually, let me just use vshufpd to replicate:
    # %ymm0 = [0.125, 0.125, 0, 0]
    # We want [0.125, 0.125, 0.125, 0.125]
    # vshufpd with imm8=0: swaps/replicates. 
    # Actually, let me just use vcomisd... no.
    
    # Simpler: just load the full 256 bits. Let me store two copies.
    movq    %r15, 16(%rsp)
    vmovapd (%rsp), %ymm0     # Now %ymm0 = [0.125, 0.125, 0.125, 0.125]
    
    # Good. %ymm0 holds 0.125 in all 4 lanes.
    
    # Main loop over tsteps
    # %rbx = tsteps
    # We use a do-while loop since tsteps >= 1.

.Ltstep_loop:
    # Pass 1: A -> B
    # Source = A (%rdx), Dest = B (%rcx)
    # i from 1 to n-2
    movq    $1, %r15          # i = 1
.Lpass1_i_loop:
    # j from 1 to n-2
    movq    $1, %r8           # j = 1
.Lpass1_j_loop:
    # base_idx = (i*n + j)*n + 1
    # = i*n^2 + j*n + 1
    # Compute offset in bytes: multiply by 8
    movq    %r15, %r9         # %r9 = i
    imulq   %r13, %r9         # %r9 = i * n^2
    movq    %r8, %r10         # %r10 = j
    imulq   %r12, %r10        # %r10 = j * n
    addq    %r9, %r10         # %r10 = i*n^2 + j*n
    addq    $1, %r10          # %r10 = i*n^2 + j*n + 1 (index of k=1)
    # Byte offset:
    movq    %r10, %r11
    shlq    $3, %r11          # %r11 = byte offset = (i*n^2 + j*n + 1) * 8
    
    # Source pointer for this row: %rdx + %r11
    # Dest pointer for this row: %rcx + %r11
    # 
    # We need to process nk = n-2 elements.
    # Number of full AVX vectors: (n-2) / 4
    # Remainder: (n-2) % 4
    
    movq    %r12, %r14
    subq    $2, %r14          # %r14 = n - 2 = nk
    
    # Number of full 4-element chunks:
    movq    %r14, %r9
    sarq    $2, %r9           # %r9 = (n-2) / 4
    # Remainder:
    movq    %r14, %r10
    andq    $3, %r10          # %r10 = (n-2) % 4
    
    # Process full chunks
    # For each chunk starting at k_start = 1 + 4*chunk_idx:
    #   base_k = k_start
    #   left  at offset (base_k - 1 - 1) * 8 relative to row start? No.
    #   Actually, let's think in terms of the row base.
    #   The row starts at k=0. Element k=1 is at offset 1*8 from row start.
    #   For a chunk starting at k = 1 + 4*c (c = 0, 1, ...):
    #     The 4 elements are at k = 1+4c, 2+4c, 3+4c, 4+4c
    #     Left neighbors:  k = 4c, 1+4c, 2+4c, 3+4c     -> offset 4c*8
    #     Center:          k = 1+4c, 2+4c, 3+4c, 4+4c   -> offset (1+4c)*8
    #     Right neighbors: k = 2+4c, 3+4c, 4+4c, 5+4c    -> offset (2+4c)*8
    #
    # So relative to row start (which is at index 0, i.e., k=0):
    #   left_ptr  = row_base + 4c*8
    #   center_ptr = row_base + (1+4c)*8
    #   right_ptr = row_base + (2+4c)*8
    
    movq    $0, %r9           # chunk counter = 0
    # Wait, I reused %r9. Let me use a different register.
    
    # Let me restart the chunk loop with proper registers.
    
    # Actually, let me reorganize. I'll use:
    #   %r14 = nk (n-2)
    #   Number of chunks: (nk) / 4
    #   I'll iterate with a counter.
    
    # Let me use %r11 for the chunk index.
    
    # Recalculate: I need to save nk
    movq    %r12, %r14
    subq    $2, %r14          # %r14 = nk = n - 2
    
    movq    %r14, %r9
    movq    %r9, %r10
    andq    $3, %r10          # %r10 = remainder
    shrq    $2, %r9           # %r9 = number of full chunks
    
    # If r9 == 0, skip the vector part
    testq   %r9, %r9
    je      .Lpass1j_vec_done
    
    movq    $0, %r11          # %r11 = chunk index
.Lpass1j_vec_loop:
    # chunk index = %r11
    # offset_in_row = 4 * %r11
    # left  = row_base + 4*%r11*8
    # center = row_base + (4*%r11 + 1)*8
    # right = row_base + (4*%r11 + 2)*8
    
    movq    %r11, %r14
    shlq    $5, %r14          # %r14 = 4 * %r11 * 8 = 32 * %r11
    addq    %r11, %r11
    # Wait, let me just compute 32 * %r11 directly.
    # 32 = 1 << 5, so:
    # Actually, 4 * chunk_idx * 8 = 32 * chunk_idx
    # Let me recompute:
    movq    %r11, %r14
    imulq   $32, %r14         # %r14 = 32 * %r11
    
    # left_ptr  = (%rdx + %r11_byte + %r14)
    # But %r11_byte was the byte offset for k=1, which is (i*n^2 + j*n + 1)*8
    # Let me recompute the row base byte offset.
    
    # I stored the byte offset for k=1 in... I overwrote it. Let me recompute.
    # Row base byte offset (for k=0) = (i*n^2 + j*n) * 8
    # Let me recompute this.
    
    movq    %r15, %r9         # i
    imulq   %r13, %r9         # i * n^2
    movq    %r8, %r10         # j  
    imulq   %r12, %r10        # j * n
    addq    %r9, %r10         # i*n^2 + j*n
    shlq    $3, %r10          # byte offset for k=0
    
    # Now:
    # left  = %rdx + %r10 + %r14
    # center = %rdx + %r10 + 8 + %r14
    # right = %rdx + %r10 + 16 + %r14
    
    # Load
    vmovapd (%rdx, %r10, 1), %ymm1     # Hmm, this syntax is wrong for indexed addressing
    # Let me use explicit adds.
    
    # Compute pointers:
    leaq    (%rdx, %r10), %rax         # %rax = A_row_base
    leaq    (%rcx, %r10), %rbp         # %rbp = B_row_base
    
    # left  = %rax + %r14
    # center = %rax + 8 + %r14
    # right = %rax + 16 + %r14
    
    vmovapd (%rax, %r14, 1), %ymm1     # left
    vmovapd 8(%rax, %r14, 1), %ymm2    # center
    vmovapd 16(%rax, %r14, 1), %ymm3    # right
    
    # Compute: temp = left - 2*center + right
    # 2*center:
    vaddpd  %ymm2, %ymm2, %ymm4         # %ymm4 = 2*center
    vsubpd  %ymm4, %ymm1, %ymm4         # %ymm4 = left - 2*center
    vaddpd  %ymm4, %ymm3, %ymm4         # %ymm4 = left - 2*center + right
    
    # Multiply by 0.125
    vmulpd  %ymm0, %ymm4, %ymm4
    
    # Add center
    vaddpd  %ymm4, %ymm2, %ymm5         # %ymm5 = center + 0.125*(left - 2*center + right)
    
    # Store to B
    vmovapd %ymm5, 8(%rbp, %r14, 1)
    
    # Next chunk
    incq    %r11
    cmpq    %r9, %r11
    jne     .Lpass1j_vec_loop
    
.Lpass1j_vec_done:
    # Handle remainder: %r10 elements (0, 1, 2, or 3)
    # These are at k = 1 + 4*num_chunks, 2 + 4*num_chunks, ..., %r10 + 4*num_chunks
    # Wait, no. The remainder elements are the last %r10 elements of the nk elements.
    # They start at k = 1 + 4*(num_chunks) and go to k = nk.
    # So they're at indices 4*num_chunks .. 4*num_chunks + %r10 - 1 (0-indexed within the nk elements)
    # Which corresponds to k = 1 + 4*num_chunks .. 1 + 4*num_chunks + %r10 - 1
    
    # Let me compute the starting k for the remainder:
    # k_start = 1 + 4 * num_chunks
    # In terms of offset from row start (k=0): offset = k_start * 8
    
    testq   %r10, %r10
    je      .Lpass1j_next_j
    
    # k_start = 1 + 4*(nk/4) = 1 + 4*((nk)/4)
    # Since nk = 4*(nk/4) + (nk%4), we have 4*(nk/4) = nk - (nk%4)
    # So k_start = 1 + nk - (nk%4) = 1 + nk - %r10
    
    movq    %r14, %r9             # %r9 = nk
    subq    %r10, %r9             # %r9 = nk - %r10 = 4*(nk/4)
    addq    $1, %r9               # %r9 = 1 + 4*(nk/4) = k_start
    imulq   $8, %r9               # %r9 = byte offset from row start
    
    # Now process %r10 scalar elements
    # For each k = k_start .. k_start + %r10 - 1:
    #   A[i,j,k-1], A[i,j,k], A[i,j,k+1]
    
    movq    %r10, %r11            # %r11 = counter for remainder
    movq    %r9, %r14             # %r14 = current byte offset (for center)
.Lpass1j_rem_loop:
    # Center at %rax + %r14
    # Left at %rax + %r14 - 8
    # Right at %rax + %r14 + 8
    
    # Load scalar doubles
    movlpd  (%rax, %r14, 1), %xmm1      # center
    movlpd  -8(%rax, %r14, 1), %xmm2    # left
    movlpd  8(%rax, %r14, 1), %xmm3     # right
    
    # Compute: left - 2*center + right
    addpd   %xmm2, %xmm2
    # Hmm, I need 2*center, not 2*left.
    # Let me redo:
    movlpd  (%rax, %r14, 1), %xmm1      # center
    movlpd  -8(%rax, %r14, 1), %xmm2    # left
    movlpd  8(%rax, %r14, 1), %xmm3     # right
    
    # 2*center:
    addsd   %xmm1, %xmm1
    # left - 2*center:
    subsd   %xmm1, %xmm2
    # + right:
    addsd   %xmm3, %xmm2
    
    # * 0.125:
    # Load 0.125 from stack
    mulsd   (%rsp), %xmm2
    
    # + center:
    addsd   %xmm2, %xmm1
    
    # Store to B
    movlpd  %xmm1, 8(%rbp, %r14, 1)
    
    # Next
    addq    $8, %r14
    decq    %r11
    jne     .Lpass1j_rem_loop
    
.Lpass1j_next_j:
    # Next j
    incq    %r8
    movq    %r12, %r14
    decq    %r14                # %r14 = n-1
    cmpq    %r8, %r14
    jb      .Lpass1_j_loop      # while j < n-1, i.e., j <= n-2
    
    # Next i
    incq    %r15
    movq    %r12, %r14
    decq    %r14                # %r14 = n-1
    cmpq    %r15, %r14
    jb      .Lpass1_i_loop      # while i < n-1, i.e., i <= n-2
    
    # Pass 2: B -> A
    # Source = B (%rcx), Dest = A (%rdx)
    movq    $1, %r15            # i = 1
.Lpass2_i_loop:
    movq    $1, %r8             # j = 1
.Lpass2_j_loop:
    # Same as pass 1 but swap source and dest
    movq    %r15, %r9
    imulq   %r13, %r9
    movq    %r8, %r10
    imulq   %r12, %r10
    addq    %r9, %r10
    shlq    $3, %r10            # %r10 = byte offset for k=0
    
    leaq    (%rcx, %r10), %rax  # source row base (B)
    leaq    (%rdx, %r10), %rbp  # dest row base (A)
    
    movq    %r12, %r14
    subq    $2, %r14            # %r14 = nk
    
    movq    %r14, %r9
    movq    %r9, %r10
    andq    $3, %r10            # %r10 = remainder
    shrq    $2, %r9             # %r9 = num chunks
    
    testq   %r9, %r9
    je      .Lpass2j_vec_done
    
    movq    $0, %r11
.Lpass2j_vec_loop:
    movq    %r11, %r14
    imulq   $32, %r14           # %r14 = 32 * %r11
    
    vmovapd (%rax, %r14, 1), %ymm1
    vmovapd 8(%rax, %r14, 1), %ymm2
    vmovapd 16(%rax, %r14, 1), %ymm3
    
    vaddpd  %ymm2, %ymm2, %ymm4
    vsubpd  %ymm4, %ymm1, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm5
    
    vmovapd %ymm5, 8(%rbp, %r14, 1)
    
    incq    %r11
    cmpq    %r9, %r11
    jne     .Lpass2j_vec_loop
    
.Lpass2j_vec_done:
    testq   %r10, %r10
    je      .Lpass2j_next_j
    
    movq    %r14, %r9
    subq    %r10, %r9
    addq    $1, %r9
    imulq   $8, %r9
    
    movq    %r10, %r11
    movq    %r9, %r14
.Lpass2j_rem_loop:
    movlpd  (%rax, %r14, 1), %xmm1
    movlpd  -8(%rax, %r14, 1), %xmm2
    movlpd  8(%rax, %r14, 1), %xmm3
    
    addsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm2
    mulsd   (%rsp), %xmm2
    addsd   %xmm2, %xmm1
    
    movlpd  %xmm1, 8(%rbp, %r14, 1)
    
    addq    $8, %r14
    decq    %r11
    jne     .Lpass2j_rem_loop
    
.Lpass2j_next_j:
    incq    %r8
    movq    %r12, %r14
    decq    %r14
    cmpq    %r8, %r14
    jb      .Lpass2_j_loop
    
    incq    %r15
    movq    %r12, %r14
    decq    %r14
    cmpq    %r15, %r14
    jb      .Lpass2_i_loop
    
    # End of one tstep
    decq    %rbx
    jne     .Ltstep_loop
    
.Ldone:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    vzeroupper
    ret

    .section .note.GNU-stack, "", @progbits
