.section .text
.globl dot
.type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    # Return value in xmm0

    vxorpd  %ymm0, %ymm0, %ymm0     # Clear vector accumulator (4 lanes)

    mov     %rdi, %rax              # rax = n
    and     $-4, %rax               # rax = n & -4 (largest multiple of 4 <= n)
    xor     %rcx, %rcx              # rcx = element index i = 0

.Lvector_loop:
    cmp     %rax, %rcx
    jae     .Lscalar_prep           # Exit vector loop if i >= n4

    vmovupd (%rsi,%rcx,8), %ymm1    # Load 4 doubles from x[i]
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1  # Multiply by y[i] (memory operand)
    vaddpd  %ymm1, %ymm0, %ymm0     # Accumulate products

    add     $4, %rcx                # i += 4
    jmp     .Lvector_loop

.Lscalar_prep:
    # Reduce ymm0 (4 partial sums) to xmm0 (scalar sum)
    vextractf128 $1, %ymm0, %xmm1   # Extract high 128 bits to xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # Add high half to low half (2 sums in xmm0)
    vhaddpd %xmm0, %xmm0, %xmm0     # Horizontal add: [s0+s1, s2+s3, ...]
    vhaddpd %xmm0, %xmm0, %xmm0     # Horizontal add: [total, total, ...]

    cmp     %rdi, %rcx
    jae     .Ldone                  # If n was multiple of 4, we are done

.Lscalar_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1    # Load x[i]
    vmulsd  (%rdx,%rcx,8), %xmm1, %xmm1  # Multiply by y[i]
    vaddsd  %xmm1, %xmm0, %xmm0     # Add to scalar accumulator (low 64 bits of xmm0)
    inc     %rcx
    cmp     %rdi, %rcx
    jb      .Lscalar_loop

.Ldone:
    vzeroupper                      # Clean upper YMM state for ABI compliance
    ret

.size dot, .-dot
