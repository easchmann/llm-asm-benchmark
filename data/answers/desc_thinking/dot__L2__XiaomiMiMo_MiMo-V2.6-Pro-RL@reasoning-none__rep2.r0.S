    .text
    .globl dot
    .type dot, @function

# double dot(long n, const double *x, const double *y)
# Arguments:
#   rdi: n (long)
#   rsi: x (pointer to double)
#   rdx: y (pointer to double)
# Returns:
#   xmm0: dot product (double)

dot:
    # Zero out the accumulator vector (y-acc for 256-bit, z-acc for 128-bit)
    vxorpd %ymm3, %ymm3, %ymm3      # ymm3 = [0.0, 0.0, 0.0, 0.0]

    movq %rdi, %rcx                 # Copy n to rcx
    xorl %eax, %eax                 # i = 0 (using eax for index to allow addressing)

    # --- Vector 256-bit Loop (4 elements per iteration) ---
    # Process while (n - i) >= 4
    leaq -4(%rdi), %r8              # r8 = n - 4
.loop_vec256_1:
    cmpq %rax, %r8
    jl .loop_vec128_2               # If i > n-4, switch to 128-bit loop

    vmovupd (%rsi,%rax,8), %ymm0    # Load 4 doubles from x
    vmovupd (%rdx,%rax,8), %ymm1    # Load 4 doubles from y
    vfmadd231pd %ymm0, %ymm1, %ymm3 # ymm3 += ymm0 * ymm1

    addq $4, %rax                   # i += 4
    # Continue if n - i >= 4 (i <= n-4)
    # The register r8 (n-4) stays the same.
    # Optimization: check against rcx (n).
    leaq 4(%rax), %r10              # r10 = i + 4 (used for comparison)
    cmpq %rcx, %r10
    jle .loop_vec256_1              # if (i + 4) <= n, loop again

    # --- Vector 128-bit Loop (2 elements per iteration) ---
.loop_vec128_2:
    # Process while (n - i) >= 2
    leaq -2(%rdi), %r8              # r8 = n - 2
.check_128:
    cmpq %rax, %r8
    jl .rem_scalar                 # If i > n-2, handle remainder scalar

    vmovupd (%rsi,%rax,8), %xmm0    # Load 2 doubles from x
    vmovupd (%rdx,%rax,8), %xmm1    # Load 2 doubles from y
    vfmadd231pd %xmm0, %xmm1, %xmm3 # xmm3 += xmm0 * xmm1

    addq $2, %rax                   # i += 2
    jmp .check_128                  # Loop again

    # --- Scalar Loop (1 element per iteration) ---
.rem_scalar:
    cmpq %rdi, %rax                 # Compare i with n
    jge .reduce                     # If i >= n, done

    vmovsd (%rsi,%rax,8), %xmm0     # Load x[i]
    vmovsd (%rdx,%rax,8), %xmm1     # Load y[i]
    vfmadd231sd %xmm0, %xmm1, %xmm3 # xmm3 += xmm0 * xmm1

    addq $1, %rax
    jmp .rem_scalar

.reduce:
    # --- Horizontal Reduction ---
    # We have the partial sums in ymm3 (indices 3,2,1,0) and xmm3 (indices 1,0).
    # Since ymm3 is the high-extended version of xmm3, the lower half is identical.
    vextractf128 $1, %ymm3, %xmm4   # xmm4 = ymm3[128:255] (indices 3, 2)
    vaddpd %xmm4, %xmm3, %xmm3      # xmm3 = [sum3+sum1, sum2+sum0]

    vhaddpd %xmm3, %xmm3, %xmm3     # xmm3 = [sum3+sum1+sum2+sum0, sum3+sum1+sum2+sum0]

    # Result is in xmm0 (which is the lower half of ymm0/vrr)
    # Actually, vfmadd placed results in ymm3. Return value must be in xmm0.
    vmovapd %xmm3, %xmm0

    vzeroupper                      # Clean up SSE/AVX state
    ret

    .size dot, .-dot
