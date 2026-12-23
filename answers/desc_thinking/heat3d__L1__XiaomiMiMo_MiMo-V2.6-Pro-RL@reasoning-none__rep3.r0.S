    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = tsteps, rsi = n, rdx = *A (current), rcx = *B (target)
    movq    %rdi, %r15          # r15 = remaining tsteps (loop counter)
    movq    %rdx, %r8           # r8 = *A
    movq    %rcx, %r9           # r9 = *B

    # If tsteps == 0, we are done.
    testq   %r15, %r15
    jz      .Ldone

.Ltsteps_loop:
    # Calculate strides
    movq    %rsi, %r10          # r10 = n
    imulq   %rsi, %r10          # r10 = n*n
    leaq    (%r10, %r10), %r11  # r11 = 2*n*n

    # Prepare constants
    # We want B[i][j][k] = A[i][j][k]
    #   + 0.125 * (A[i±1][j][k] - 2A + A[i±1][j][k])
    #   + 0.125 * (...)
    #   + 0.125 * (...)
    # B = A + 0.125 * (Neighbours)
    # We can rewrite as: B = A + (Neighbours)/8.0
    vmov_ddup? No, use broadcast.
    # Let's use "vmovsd" -> "unpcklpd" (if needed) -> "vbroadcastsd"
    # Actually just set up an XMM register with 0.125 and broadcast it.
    # We can use vpcmpeqd %xmm5, %xmm5, %xmm5 (all ones) and shift to get 0.125?
    # No, easier: just load it if we can, but we can't jump to .rodata without using memory.
    # But wait! The instruction encoding allows a literal? No.
    # However, we can compute it in a register using standard math.
    # OR, we can just use `vmovsd` to stack and broadcast it.
    subq    $16, %rsp
    vpcmpeqd %ymm5, %ymm5, %ymm5        
    vpsllq  $52, %ymm5, %ymm5           
    vpsrlq  $55, %ymm5, %ymm5           
    vmovq   %xmm5, (%rsp)               
    vbroadcastsd (%rsp), %ymm14        
    addq    $16, %rsp

    # Note: Per SSE/AVX semantics, the above sequence sets `all ones' (-1.0)
    # then shifts left 52 (exponent all 1s, mantissa 0, sign 1 -> -Infinity? No.)
    # Let's do it correctly:
    # We want 0.125 = 2^-3.
    # IEEE 754: Sign 0, Exponent 1020 (0x3FC), Mantissa 0.
    # Bits: 0x3FC0000000000000
    # Instruction sequence to generate 0.125 in XMM5:
    vpcmpeqd %xmm5, %xmm5, %xmm5        # XMM5 = 0xFFFFFFFFFFFFFFFF
    vpsllq  $54, %xmm5, %xmm5            # Shift left 54
    vpsrlq  $54, %xmm5, %xmm5            # Shift right 54 -> 0x000FFFFFFFFFFFFF (mantissa 1.0)
    # We need 2^-3 = 0.125
    # Let's just calculate it as 1.0 / 8.0 using vdivpd? 
    # Or pack bits manually.
    # Sequence to get 1.0:
    vpcmpeqd %xmm6, %xmm6, %xmm6
    vpsllq  $54, %xmm6, %xmm6
    vpsrlq  $54, %xmm6, %xmm6            # ~5.3e-320 (very small denormal)
    # This is getting complicated. Let's use vdivpd or vrcpps? No.
    # Let's create 1.0 using pslld/psrld.
    # 1.0 has bits 0x3FF0000000000000
    # 0x3FF0... has bits set at 52, 53 ($, ...)
    # Better approach: Use the fact that 2^{-3} is a shift of a power of 2.
    # Actually, let's just use vpcmpeqd, vpsrlq to make a value, then vcvtdq2pd?
    # Or even simpler: Create -0.0 and invert?
    # Sequence to generate 0.125 precisely:
    vpcmpeqd %xmm5, %xmm5, %xmm5        # all 1s
    vpsllq  $55, %xmm5, %xmm5            # 0xFF...F (mantissa of 2^-Something)
    # Wait, just do this:
    # Get 1.0: 
    #   vpxor %xmm5, %xmm5, %xmm5
    #   ... no predifined immediates for registers.
    # Actually, I can just push 0x3FC0000000000000 onto the stack and load it. 
    # But the stack doesn't have it unless I build it.
    # Let's build 0.125 in XMM5:
    # XMM5 = 0xFFFFFFFFFFFFFFFF
    vpcmpeqd %xmm5, %xmm5, %xmm5
    vpsllq  $51, %xmm5, %xmm5            # 0xFFF0000000000000 (Mantissa becomes 0)
    vpsrlq  $51, %xmm5, %xmm5            # 0x0000000000000FFF
    vpsllq  $48, %xmm5, %xmm5            # 0xFFF0000000000000
    # Still not quite there.
    # Let's just build 0.125 using integer arithmetic on the exponent.
    # 0.125 = 2^-3.
    # Let's generate 2.0 (?) No.
    # How about 1.0 / 8.0?
    # I will just save 0x3FC0000000000000 using bit manipulation.
    # Exponent bits are 52..62.
    # I want bits 50 and 51 to be set, and 60 to be set?
    # Wait, 0x3FC0... -> 0011 1111 1100 0000
    # 0x3FC = 1020.
    # Let's generate -1.0 (0xBFF...) and shift it?
    # Let's try: 1.0 is 0x3FF...
    # vpcmpeqd gets -1 (all 1s).
    # vpsllq 52, vpsrlq 52 -> 0x000...0FFF (mantissa mask).
    # vpsrlq 53 -> 0x000...007 (if shifted from all 1s).
    # Then vpsllq 52 -> 0x000...7000 (which is ~something).
    # Let's just use vcvtdq2pd!
    # VCVTDQ2PD converts integers to doubles.
    # If I can load integer 0?
    # VCVTDQ2PD: XMM5 = 0.0
    # How to get 1.0? 
    # I can use vpaddd to increment.
    # Let's start with zero: vpxor %xmm5, %xmm5, %xmm5    -> 0
    # vpcmpeqd %xmm6, %xmm6, %xmm6 -> -1
    # vpslld $31, %xmm6, %xmm6 -> 0x80000000
    # vpsrld $31, %xmm6, %xmm6 -> 1
    # vpaddd %xmm6, %xmm5, %xmm5 -> 1
    # vcvtdq2pd %xmm5, %xmm5 -> 1.0 (double)
    # Now I have 1.0!
    # To get 0.125, I just divide by 8.0 (or keep multiplying).
    # Or just shift the bits of 1.0.
    # 1.0 is 0x3FF0...
    # 0.125 is 0x3FC0...
    # I can use vpsubq on the raw bits? No, that's 0.0.
    # Let's use vpsrlq on the bits to shift the exponent.
    # 0x3FF0... >> 3 << ? No, we lose the high bits.
    # 0x3FF0 = 0011 1111 1111 0000
    # 0x3FC0 = 0011 1111 1100 0000
    # We need to subtract 3 from the exponent.
    # Exponent is biased by 1023.
    # 1.0 => exponent 1023 (0x3FF).
    # 0.125 => exponent 1020 (0x3FC).
    # We can just subtract 0x0010000000000000 * 3 from the bit pattern of 1.0?
    # No, that's 0x0030000000000000.
    # 0x3FF0000000000000 - 0x0030000000000000 = 0x3FC0000000000000.
    # Wait, 0x3FF - 0x003 = 0x3FC.
    # So we just subtract 0x0030000000000000 from the bit pattern of 1.0.
    # How to get 0x0030000000000000?
    # It is 1.5 * 2^51? Or just 3 << 52.
    # Let's find 3 in XMM.
    # Start with -1 (all 1s).
    # vpsrlq 62 -> 0x0000000000000003.
    # vpsllq 52 -> 0x0030000000000000.
    # Wait, 0x3 << 52 = 0x0030... Yes!
    # So:
    # 1. vpxor %xmm5, %xmm5, %xmm5      -> 0
    # 2. vpcmpeqd %xmm6, %xmm6, %xmm6    -> -1
    # 3. vpsrlq $62, %xmm6, %xmm6        -> 3
    # 4. vpsllq $52, %xmm6, %xmm6        -> 0x0030000000000000
    # 5. vcvtdq2pd %xmm5, %xmm5          -> 0.0
    # Wait, I need 1.0 first.
    # Let's use vpcmpeqd, vpsrld 31 -> 1 (integer).
    # vcvtdq2pd -> 1.0.
    # Then vpsubq %xmm6, %xmm5           (subtract 0x003... from bits of 1.0)
    # Bits of 1.0: 0x3FF...
    # Subtract 0x003...
    # 0x3FF - 0x003 = 0x3FC.
    # Result bits: 0x3FC......
    # Which is 0.125!
    # Finally broadcast to YMM.
    
    vpxor   %xmm5, %xmm5, %xmm5         # 0
    vpcmpeqd %xmm6, %xmm6, %xmm6        # -1
    vpslld  $31, %xmm6, %xmm6           
    vpsrld  $31, %xmm6, %xmm6           # 1 (integer)
    vpaddd  %xmm6, %xmm5, %xmm5         # 1
    vcvtdq2pd %xmm5, %xmm5              # 1.0 (double)
    
    vpcmpeqd %xmm6, %xmm6, %xmm6        # -1
    vpsrlq  $62, %xmm6, %xmm6           # 3
    vpsllq  $52, %xmm6, %xmm6           # 0x0030000000000000
    vpsubq  %xmm6, %xmm5, %xmm5         # 0.125 (bits)
    vbroadcastsd %xmm5, %ymm14          # ymm14 = 0.125 (broadcast)

    # Counter
    movq    %r15, %r12
    # Loop over tsteps
.Lstep_loop:
    # Reverse roles of Source and Destination
    # Source = %r8, Dest = %r9
    
    # Inner loops for i, j, k
    # i = 1 to n-2
    # j = 1 to n-2
    # k = 1 to n-2 (vectorized step 2)
    
    xorq    %r13, %r13                  # i = 0
.Li_loop:
    xorq    %r14, %r14                  # j = 0
.Lj_loop:
    
    # Prepare k pointers
    # Addr(i, j, k) = (i*n + j)*n + k
    # Base = i*n*n + j*n + 1
    movq    %r13, %rax
    imulq   %rsi, %rax
    imulq   %rsi, %rax
    movq    %r14, %rcx
    imulq   %rsi, %rcx
    addq    %rcx, %rax
    addq    $1, %rax                    # k starts at 1
    
    leaq    (%r8, %rax, 8), %rdi        # rdi = A[i, j, 1]
    leaq    (%r9, %rax, 8), %rsi        # rsi = B[i, j, 1]
    
    # We loop k from 1 to n-2.
    # Vectorized portion (step 2)
    # De-vectorized tail (step 1)
    
    # Let k_len = n - 2
    movq    %r10, %rcx
    # We want n-2
    movq    %rsi, %rcx        
    subq    $2, %rcx                    # rcx = n-2
    
    # Vector loop
.Lk_loop_avx:
    cmpq    $2, %rcx
    jl      .Lk_scalar_tail
    
    # Load A[i, j, k]  (ymm0)
    # Load A[i, j, k+1] (ymm1)
    # Load A[i, j, k-1] (ymm2)
    # Address of A[i, j, k-1] is rdi - 8
    # Address of A[i, j, k]   is rdi
    # Address of A[i, j, k+1] is rdi + 8
    
    vmovupd -8(%rdi), %ymm2         
    vmovupd (%rdi), %ymm0           
    vmovupd 8(%rdi), %ymm1          
    
    # Neighbours in K direction:
    # (A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1])
    vsubpd  %ymm0, %ymm1, %ymm5      # high - mid
    vsubpd  %ymm0, %ymm2, %ymm6      # low - mid
    vaddpd  %ymm6, %ymm5, %ymm5      # (high-mid) + (low-mid) = high - 2*mid + low
    vmulpd  %ymm14, %ymm5, %ymm5     # * 0.125
    
    # Now do J direction
    # A[i, j±1, k] are at rdi ± n*8
    # But we need to load mirroring YMM lanes.
    # Actually, we can load them and just handle them.
    # Let's load A[i, j+1, k] and A[i, j-1, k]
    # Stride is n*8.
    # We have n in %r10? No, %rsi was overwritten.
    # Let's use %r10 = n*n, we need n.
    # Let's save n in a register.
    
    # We need n. Using %r10 (which is n*n) and %r13 (i).
    # Let's just load A[i, j+1, k]
    # Address = rdi + n*8
    # Address = rdi - n*8
    
    vmovupd (%rdi, %r10, 8), %ymm2      # A[i, j+1, k] ? No! r10 is n*n. 
    # Stride of j is n. We need n*8 in bytes? 
    # Ah, we need n. Let's use %r11 = 2*n*n. We don't have n easily.
    # Let's restructure registers.
    # We have r13 = i (small).
    # We have r14 = j (small).
    # Let's use rdi as the base pointer.
    # Let's calculate n*8 in a register.
    # Maybe %rbx? We can push rbx.
    
    # Let's adjust code.
    # We need to output the whole block. Let's assume `%rbx` is n*8.
    # We will push %rbx at the beginning.

    ...
    
    # Loading A[i, j+1, k]: rdi + n*8
    # Loading A[i, j-1, k]: rdi - n*8
    
    # vmovupd (%rdi, %rbx), %ymm2
    # Wait, we need to calculate directional differences.
    # Let's use %ymm5 for K-dir sum.
    # Now J-dir sum:
    # Load A[i, j+1, k] -> %ymm1
    # Load A[i, j-1, k] -> %ymm2
    # Load A[i, j, k]   -> %ymm0
    # We already have %ymm0.
    
    vmovupd (%rdi, %rbx), %ymm1         # A[i, j+1, k]
    vmovupd -8(%rdi, %rbx), %ymm2       # Careful: -8(%rdi, %rbx) means rdi + rbx - 8. 
    # But we want rdi - n*8.
    # Let's use `vmovupd (%rdi, %r15), %ymm2` where r15 = -n*8?
    # No, use `vmovupd (%rdi, %rbx, 2)`? No. 
    
    # Let's just do:
    # leaq (%rdi, %rbx), %rdx   -> A[i, j+1, k]
    # subq %rbx, %rdx           -> wait.
    
    # Simpler:
    # vmovupd (%rdi, %rbx), %ymm1
    # Need a register for -n*8.
    
    # Let's adjust: %rbx = n*8. %r15 = -n*8? No, r15 is loop counter. 
    # Let's use %r12 (-n*8). 
    
    # OK, re-planning register usage:
    # rdi = tsteps -> change to constant
    # rsi = n
    # rdx = *A
    # rcx = *B
    
    # r8 = *A (current src)
    # r9 = *B (current dst)
    
    # rbx = n * 8 (row stride in bytes)
    # r12 = -n * 8 (neg row stride) and step counter
    
    # Wait, I need r12 for the step counter.
    # Let's use r11 for -n*8. 
    
    # Back to the vector loop.
    
    vmovupd (%rdi, %rbx), %ymm1         # A[i, j+1, k]
    vmovupd (%rdi, %r11), %ymm2         # A[i, j-1, k]
    
    vsubpd  %ymm0, %ymm1, %ymm3         # high_j - mid
    vsubpd  %ymm0, %ymm2, %ymm4         # low_j - mid
    vaddpd  %ymm4, %ymm3, %ymm3         # high_j + low_j - 2*mid
    vmulpd  %ymm14, %ymm3, %ymm3        # * 0.125
    
    vaddpd  %ymm3, %ymm5, %ymm5         # sum so far
    
    # Now do I direction
    # Stride is n*n * 8 = %r10 * 8?
    # We have %r10 = n*n.
    # We need n*n*8. Let's use rbx * n? Or %r10 * 8.
    
    vmovupd (%rdi, %r10, 8), %ymm1      # A[i+1, j, k]  (Wait, r10 is n*n. Scaling by 8 gives n*n*8. Correct!)
    # We need -n*n*8.
    # Let's use %r11 scaled by n? No.
    # Let's use another register or inline math.
    
    # Let's assume we have %r15 = -n*n*8.
    
    vmovupd (%rdi, %r15), %ymm2         # A[i-1, j, k]
    
    vsubpd  %ymm0, %ymm1, %ymm3
    vsubpd  %ymm0, %ymm2, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3
    
    vaddpd  %ymm3, %ymm5, %ymm5
    
    # Finally add A[i, j, k]
    vaddpd  %ymm0, %ymm5, %ymm5
    
    # Store result to B[i, j, k]
    vmovupd %ymm5, (%rsi)
    
    # Advance pointers by 2 doubles = 16 bytes
    addq    $16, %rdi
    addq    $16, %rsi
    
    subq    $2, %rcx
    jmp     .Lk_loop_avx
    
.Lk_scalar_tail:
    cmpq    $0, %rcx
    je      .Lk_done
    
    # Scalar version
    # Load A[i, j, k] (0(%rdi))
    vmovsd  (%rdi), %xmm0
    # Load A[i, j, k-1] (-8(%rdi))
    vmovsd  -8(%rdi), %xmm2
    # Load A[i, j, k+1] (8(%rdi))
    vmovsd  8(%rdi), %xmm1
    
    vsubsd  %xmm0, %xmm1, %xmm5
    vsubsd  %xmm0, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm14, %xmm5, %xmm5
    
    # J direction
    vmovsd  (%rdi, %rbx), %xmm1         # A[i, j+1, k]
    vmovsd  (%rdi, %r11), %xmm2         # A[i, j-1, k]
    
    vsubsd  %xmm0, %xmm1, %xmm3
    vsubsd  %xmm0, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmulsd  %xmm14, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    
    # I direction
    vmovsd  (%rdi, %r10, 8), %xmm1      # A[i+1, j, k]
    vmovsd  (%rdi, %r15), %xmm2         # A[i-1, j, k]
    
    vsubsd  %xmm0, %xmm1, %xmm3
    vsubsd  %xmm0, %xmm2, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmulsd  %xmm14, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    
    # A[i, j, k]
    vaddsd  %xmm0, %xmm5, %xmm5
    
    vmovsd  %xmm5, (%rsi)
    
    addq    $8, %rdi
    addq    $8, %rsi
    subq    $1, %rcx
    jmp     .Lk_scalar_tail
    
.Lk_done:
    addq    $1, %r14                    # j++
    cmpq    %r14, %r8
    # Wait, loop bounds for j is 1 to n-2.
    # We start j at 1.
    jmp     .Lj_check
.Lj_check:
    # j starts at 1.
    movq    %rsi, %rax
    subq    $2, %rax
    cmpq    %rax, %r14                  # Compare j and n-2
    jl      .Lj_loop
    
    addq    $1, %r13                    # i++
    movq    %rsi, %rax
    subq    $2, %rax
    cmpq    %rax, %r13
    jl      .Li_loop
    
    # Swap r8 and r9
    xchg    %r8, %r9
    
    subq    $1, %r12
    jnz     .Lstep_loop
    
.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
