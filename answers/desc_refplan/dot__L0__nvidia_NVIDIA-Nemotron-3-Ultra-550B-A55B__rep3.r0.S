.text
.globl dot
.type dot, @function
dot:
    /* Arguments: rdi = n, rsi = x, rdx = y */
    /* Return:    xmm0 = sum */

    vxorpd  %ymm0, %ymm0, %ymm0         # Clear vector accumulator (4 lanes)

    movq    %rdi, %rax                  # rax = n
    andq    $-4, %rax                   # rax = n & -4 (vector loop trip count)
    xorq    %rcx, %rcx                  # rcx = element index i = 0

.Lvec_loop:
    cmpq    %rax, %rcx
    jge     .Lsca_loop                  # Exit vector loop when i >= n&-4

    vmovupd (%rsi,%rcx,8), %ymm1        # Load 4 doubles from x[i]
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1 # Multiply by 4 doubles from y[i]
    vaddpd  %ymm1, %ymm0, %ymm0         # Accumulate into ymm0

    addq    $4, %rcx                    # i += 4
    jmp     .Lvec_loop

.Lsca_loop:
    /* Reduce 4 lanes in ymm0 to a single scalar in xmm0 */
    vextractf128 $1, %ymm0, %xmm1       # xmm1 = upper 128 bits of ymm0
    vaddpd  %xmm1, %xmm0, %xmm0         # Add upper 2 lanes to lower 2 lanes
    vhaddpd %xmm0, %xmm0, %xmm0         # Horizontal add: xmm0[0] = sum of all 4 lanes

    /* Scalar cleanup for remaining (n % 4) elements */
    cmpq    %rdi, %rcx
    jge     .Lend                       # Done if i >= n

.Lsca_body:
    vmovsd  (%rsi,%rcx,8), %xmm1        # Load x[i]
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1 # Multiply by y[i]
    vaddsd  %xmm1, %xmm0, %xmm0         # Accumulate
    incq    %rcx                        # i += 1
    cmpq    %rdi, %rcx
    jl      .Lsca_body

.Lend:
    vzeroupper                          # Clean upper YMM state for SSE compatibility
    ret

.size dot, .-dot
