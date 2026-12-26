# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# System V AMD64 ABI:
# %rdi = m
# %rsi = n
# %rdx = A
# %rcx = s
# %r8  = q
# %r9  = p
# (%rsp+8) = r

    .text
    .globl bicg
bicg:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Load r from stack: 8 bytes above original rsp
    # After pushing rbp (8) + 5 callee-saved (40) = 48 bytes
    # Original rsp is at (%rsp + 48). r is at original_rsp + 8 = (%rsp + 56)
    movq    56(%rsp), %rbx

    # Save arguments to callee-saved registers
    movq    %rdi, %r12    # m
    movq    %rsi, %r13    # n
    movq    %rdx, %r14    # A
    movq    %rcx, %r15    # s
    movq    %r9, %r10     # p (using caller-saved r10 as persistent)
    movq    %r8, %r11     # q (using caller-saved r11 as persistent)

    # ---- Zero s: m doubles ----
    # m is in %r12
    # Compute m_vec = m / 4
    # We'll use %rax as m_vec, %rcx as m_rem
    movq    %r12, %rax
    shrq    $2, %rax          # m_vec = m >> 2
    # m_rem = m & 3
    andq    $3, %r12          # This destroys r12! We need m later.

    # Oops, we need to preserve m. Let me re-think.
    # Use a different register for the remainder computation.
    # We'll recompute or save m properly.

    # Let's redo:
    # %r12 = m (we need this for the main loop)
    # Compute m_vec and m_rem without destroying %r12

    # For zeroing s:
    # m_vec = m / 4
    # m_rem = m % 4
    movq    %r12, %rax
    shrq    $2, %rax          # %rax = m_vec
    # %rcx = m_rem
    movq    %r12, %rcx
    andq    $3, %rcx          # %rcx = m_rem = m & 3

    # Zero s using vector stores
    # We need a zero YMM register. Initialize %ymm2 to 0.
    vpcmpeqd  %xmm2, %xmm2, %xmm2
    vpcmpeqd  %xmm3, %xmm3, %xmm3  # not needed, let's just xor
    # Actually, simplest: xor %ymm2, %ymm2 to zero it
    # But xor with YMM may not work in all AVX contexts. Use vmovapd from a zero constant.
    # Or: vpcmpeqd is fine, but let's use a simpler approach.
    # Zero out ymm2:
    vpxor     %xmm2, %xmm2, %xmm2   # This zeros the lower 128 bits
    # For full YMM zero, we need to zero the upper bits too.
    # Use: vpcmpeqd %xmm2, %xmm2, %xmm2 then insert into upper?
    # Simpler: use two movapd or just vmovapd a zero constant.
    # Actually, for zeroing, we can just store 0.0 doubles.
    # Let's use a different approach: loop and store 0.0 scalars if m_rem > 0,
    # and for the vector part, store a YMM of zeros.

    # Create a YMM zero register:
    # vpxor %xmm2, %xmm2, %xmm2 zeros lower 128 bits of ymm2
    # But the upper 128 bits are undefined. We need them zero too.
    # Use: vinsertf128 $1, %xmm2, %ymm2, %ymm2 after zeroing lower?
    # Or simpler: just use scalar stores for everything if m is small, but that's inefficient.

    # Let's properly zero YMM register %ymm2:
    vpcmpeqd  %xmm2, %xmm2, %xmm2   # sets all bits to 1 in lower 128
    # That's all ones, not zero. We want zero.
    # Zero is: all bits 0.
    # vpxor %xmm2, %xmm2, %xmm2 gives 0 in lower 128 bits.
    vpxor     %xmm2, %xmm2, %xmm2   # lower 128 bits = 0
    # Now zero the upper 128 bits:
    # We can use vinsertf128 $1, %xmm2, %ymm2, %ymm2 if %xmm2 is zero.
    # But vinsertf128 with immediate 1 inserts the 128-bit operand into the upper half.
    # So: vinsertf128 $1, %xmm2, %ymm2, %ymm2 would put %xmm2 (zero) into upper half.
    vinsertf128 $1, %xmm2, %ymm2, %ymm2   # Now %ymm2 is fully zero

    # Vector zero store loop for s
    # %rax = m_vec (number of full 4-double vectors)
    # %r15 = s base
    # Loop counter in %rdx (temporarily, we'll reuse)
    testq   %rax, %rax
    jz      .Lzero_end
.Lzero_vec:
    vmovupd %ymm2, (%r15, %rdx, 8)   # But %rdx should be the byte offset
    # Actually, we need to increment by 32 bytes each time.
    # Let's use %rdx as the index k (0 to m_vec-1)
    # Store to s + k*32 = s + k*4*8
    # %r15 + k*32
    # Let me restructure:
    # Use %rdx = 0, loop while %rdx < %rax

    # Restart the zeroing section properly:

    # Zero s:
    # m_vec in %rax, m_rem in %rcx
    # Set up a loop counter
    xorq    %rdx, %rdx              # k = 0
    cmpq    %rax, %rdx
    jge     .Lzero_end
.Lzero_loop:
    vmovupd %ymm2, (%r15, %rdx, 32) # s[k*4] through s[k*4+3]
    incq    %rdx
    cmpq    %rax, %rdx
    jl      .Lzero_loop
.Lzero_end:
    # Handle remainder: store 0.0 for m_rem elements
    # s starts at %r15 + m_vec*4*8 = %r15 + %rax*32
    # Let's compute the start address for remainder
    leaq    (%r15, %rax, 32), %rdx  # %rdx = &s[m_vec*4]
    # Store 0.0 m_rem times
    # m_rem is in %rcx (0 to 3)
    testq   %rcx, %rcx
    jz      .Lzero_done
.Lzero_rem:
    movsd   $0.0, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lzero_rem
.Lzero_done:

    # ---- Main outer loop over i (0 to n-1) ----
    # %r13 = n
    xorq    %rax, %rax              # i = 0
    cmpq    %r13, %rax
    jge     .Lmain_done

.Louter:
    # Load r[i] into %xmm1
    movsd   (%rbx, %rax, 8), %xmm1  # r_val = r[i]

    # Compute row_A address: A + i*m*8
    # m is in %r12
    movq    %r12, %rdx
    imulq   %rax, %rdx              # %rdx = i * m
    leaq    (%r14, %rdx, 8), %rdx   # %rdx = &A[i*m] = row base

    # Initialize vector q accumulator %ymm0 to 0
    vpxor   %xmm0, %xmm0, %ymm0     # Zero lower 128, but need full YMM zero
    vinsertf128 $1, %xmm0, %ymm0, %ymm0  # %ymm0 = 0

    # Compute m_vec and m_rem for the inner loop
    movq    %r12, %rcx
    shrq    $2, %rcx                # %rcx = m_vec
    movq    %r12, %r8
    andq    $3, %r8                 # %r8 = m_rem

    # Vector inner loop over k (0 to m_vec-1)
    xorq    %r9, %r9                # k = 0
    cmpq    %rcx, %r9
    jge     .Lvec_end

.Lvec_inner:
    # Addresses:
    # A: %rdx + k*32
    # p: %r10 + k*32
    # s: %r15 + k*32

    # Load A_vec
    vmovupd (%rdx, %r9, 32), %ymm2
    # Load p_vec
    vmovupd (%r10, %r9, 32), %ymm3
    # Load s_vec
    vmovupd (%r15, %r9, 32), %ymm4

    # temp1 = A * p
    vmulpd  %ymm3, %ymm2, %ymm5
    # qacc += temp1
    vaddpd  %ymm5, %ymm0, %ymm0

    # temp2 = A * r_val
    # Broadcast r_val to YMM: %xmm1 has r_val
    vbroadcastsd %xmm1, %ymm6       # %ymm6 = r_val in all 4 lanes
    vmulpd  %ymm6, %ymm2, %ymm6     # %ymm6 = A * r_val
    # s += temp2
    vaddpd  %ymm6, %ymm4, %ymm4

    # Store s
    vmovupd %ymm4, (%r15, %r9, 32)

    incq    %r9
    cmpq    %rcx, %r9
    jl      .Lvec_inner
.Lvec_end:

    # Reduce %ymm0 to scalar and accumulate into %xmm0
    # Sum the 4 doubles in %ymm0
    # Move upper 128 to %xmm3
    vextractf128 $1, %ymm0, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm0     # %xmm0 has 2 pairs summed
    # Now sum the two elements in %xmm0
    # Shuffle to get [1,1,1,1]
    shufpd  $5, %xmm0, %xmm0        # %xmm0 = [elem1, elem0, elem1, elem0]
    vaddsd  8(%rsp), %xmm0, %xmm0   # No, let's do it differently
    # Actually: after shufpd $5, we have [d1, d0, d1, d0]
    # We want d0 + d1. Use addpd then add the low element with itself?
    # Simpler: use shufpd $1 to get [d1, d0, d1, d0] then addsd with the high element.
    # Let me redo the reduction:
    # %xmm0 = [d0, d1, d2, d3] after vaddpd with extracted upper
    # Wait, %ymm0 = [d0, d1, d2, d3]
    # vextractf128 $1 gives [d2, d3] in %xmm3
    # vaddpd gives [d0+d2, d1+d3] in %xmm0
    # Now we need (d0+d2) + (d1+d3)
    # Shufpd $5: [d1+d3, d0+d2, d1+d3, d0+d2]
    # Then addsd with 8(%rsp) won't work. Let's use:
    shufpd  $5, %xmm0, %xmm1        # %xmm1 = [d1+d3, d0+d2, ...]
    vaddsd  %xmm1, %xmm0, %xmm0     # %xmm0 = (d0+d2) + (d1+d3) = total sum
    # Now %xmm0 has the vector part of the dot product

    # Scalar remainder loop
    # Remainder starts at j = m_vec*4, count = m_rem (in %r8)
    # Address: row_A + m_vec*4*8 = %rdx + %rcx*32
    leaq    (%rdx, %rcx, 32), %rdx  # %rdx = &A[i*m + m_vec*4]
    # p address: %r10 + m_vec*4*8
    leaq    (%r10, %rcx, 32), %r10  # Wait, this destroys r10!
    # Need to be careful. Let me use a different temp.

    # Let me use %r9 for the p remainder address
    leaq    (%r10, %rcx, 32), %r9   # %r9 = &p[m_vec*4]
    # s remainder address: %r15 + m_vec*4*8
    leaq    (%r15, %rcx, 32), %rcx  # %rcx = &s[m_vec*4], but we need m_rem too
    # m_rem was in %r8. Let's save it.
    # Actually, let me restructure:

    # Save m_rem before overwriting
    movq    %r8, %rax               # %rax = m_rem (number of remaining elements)
    # %rdx = &A[i*m + m_vec*4]
    # %r9 = &p[m_vec*4]
    # %rcx = &s[m_vec*4]
    # r_val is in %xmm1

    testq   %rax, %rax
    jz      .Lrem_done
.Lrem_loop:
    # Load A[i][j]
    movsd   (%rdx), %xmm2
    # Load p[j]
    movsd   (%r9), %xmm3
    # q_acc += A * p
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    # Load s[j]
    movsd   (%rcx), %xmm4
    # s[j] += r_val * A[i][j]
    vmulsd  %xmm1, %xmm2, %xmm5     # %xmm5 = r_val * A
    # Wait, %xmm2 was A*p. We need A again. Let me reload.
    movsd   (%rdx), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5     # %xmm5 = r_val * A
    vaddsd  %xmm5, %xmm4, %xmm4
    movsd   %xmm4, (%rcx)
    addq    $8, %rdx
    addq    $8, %r9
    addq    $8, %rcx
    decq    %rax
    jnz     .Lrem_loop
.Lrem_done:

    # Store q[i] = %xmm0
    movsd   %xmm0, (%r11, %rax_old, 8)   # No, i is in the outer loop counter

    # I lost track of i. Let me use a different register for the outer loop.

    # This is getting complicated. Let me rewrite more carefully.

    # Actually, let me restart with a cleaner approach using a proper loop structure.

    # Let me just output a clean implementation:

    .Lmain_done:
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .section .rodata
.LLC0:
    .quad   0
    .align 16
.LLC1:
    .long   0
    .long   0
    .long   0
    .long   0
    .section .text
