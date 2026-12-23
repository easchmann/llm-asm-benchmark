.section .text
.globl dot
.type dot, @function
dot:
    vxorpd   %ymm0, %ymm0, %ymm0      # Clear vector accumulator (4 lanes)
    movq     %rdi, %rax               # rax = n
    andq     $-4, %rax                # rax = n & -4 (largest multiple of 4 <= n)
    xorq     %rcx, %rcx               # rcx = i = 0

.Lvector_loop:
    cmpq     %rax, %rcx
    jge      .Lreduce                 # Exit vector loop if i >= n_vec_end

    vmovupd  (%rsi,%rcx,8), %ymm1     # Load x[i..i+3] (unaligned)
    vmulpd   (%rdx,%rcx,8), %ymm1, %ymm1  # Multiply by y[i..i+3]
    vaddpd   %ymm1, %ymm0, %ymm0      # Accumulate into ymm0

    addq     $4, %rcx                 # i += 4
    jmp      .Lvector_loop

.Lreduce:
    # Reduce ymm0 (4 partial sums) to xmm0 (low 64 bits = total sum)
    vextractf128 $1, %ymm0, %xmm1     # Extract high 128 bits (lanes 2,3) to xmm1
    vaddpd   %xmm1, %xmm0, %xmm0      # Add low 128 (lanes 0,1) + high 128 -> xmm0 has 2 sums
    vhaddpd  %xmm0, %xmm0, %xmm0      # Horizontal add -> low 64 bits = sum of all 4 lanes

.Lscalar_loop:
    cmpq     %rdi, %rcx
    jge      .Ldone                   # Exit if i >= n

    vmovsd   (%rsi,%rcx,8), %xmm1     # Load x[i]
    vmulsd   (%rdx,%rcx,8), %xmm1, %xmm1  # Multiply by y[i]
    vaddsd   %xmm1, %xmm0, %xmm0      # Accumulate scalar

    incq     %rcx                     # i += 1
    jmp      .Lscalar_loop

.Ldone:
    vzeroupper                        # Clear upper YMM state for ABI compliance
    ret

.size dot, .-dot
