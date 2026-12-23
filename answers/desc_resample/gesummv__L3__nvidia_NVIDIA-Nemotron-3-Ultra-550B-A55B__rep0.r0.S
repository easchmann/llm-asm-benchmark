.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # Parameters (System V AMD64 ABI):
    # %rdi = n (long)
    # %xmm0 = alpha (double)
    # %xmm1 = beta (double)
    # %rsi = A (const double*)
    # %rdx = B (const double*)
    # %rcx = tmp (double*, unused)
    # %r8  = x (const double*)
    # %r9  = y (double*)

    # Copy n to a non-volatile register for the outer loop
    mov     %rdi, %r10            # %r10 = n
    # Compute vector loop limit (largest multiple of 4 <= n)
    mov     %r10, %r11
    and     $-4, %r11             # %r11 = n & -4
    # Compute row stride in bytes (n * 8)
    lea     (,%r10,8), %rdi       # %rdi = stride

    # Broadcast alpha and beta to YMM registers for later scaling
    vbroadcastsd %xmm0, %ymm2     # %ymm2 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm1, %ymm3     # %ymm3 = [beta, beta, beta, beta]

    # Row pointers: %rsi = current row of A, %rdx = current row of B
    # Row index i in %rax
    xor     %rax, %rax            # i = 0

.Louter:
    # Initialize vector accumulators to zero
    vxorpd  %ymm0, %ymm0, %ymm0   # vaccA = 0
    vxorpd  %ymm1, %ymm1, %ymm1   # vaccB = 0
    xor     %rcx, %rcx            # j = 0

.Lvec_loop:
    cmp     %r11, %rcx
    jge     .Lvec_done

    # Load 4 elements of x
    vmovupd (%r8,%rcx,8), %ymm4
    # Load 4 elements of A row
    vmovupd (%rsi,%rcx,8), %ymm5
    # Multiply and accumulate into vaccA
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    # Load 4 elements of B row
    vmovupd (%rdx,%rcx,8), %ymm5
    # Multiply and accumulate into vaccB
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    add     $4, %rcx
    jmp     .Lvec_loop

.Lvec_done:
    # Horizontal sum of vaccA (ymm0) -> xmm0
    vextractf128 $1, %ymm0, %xmm5
    vaddpd       %xmm5, %xmm0, %xmm0
    vhaddpd      %xmm0, %xmm0, %xmm0   # xmm0[0] = sumA

    # Horizontal sum of vaccB (ymm1) -> xmm1
    vextractf128 $1, %ymm1, %xmm5
    vaddpd       %xmm5, %xmm1, %xmm1
    vhaddpd      %xmm1, %xmm1, %xmm1   # xmm1[0] = sumB

    # Scalar remainder loop (j from vec_limit to n-1)
    cmp     %r10, %rcx
    jge     .Lrem_done
.Lrem_loop:
    vmovsd  (%r8,%rcx,8), %xmm4          # x[j]
    vmovsd  (%rsi,%rcx,8), %xmm5         # A[i,j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0          # sumA += A[i,j]*x[j]

    vmovsd  (%rdx,%rcx,8), %xmm5         # B[i,j]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1          # sumB += B[i,j]*x[j]

    inc     %rcx
    cmp     %r10, %rcx
    jl      .Lrem_loop
.Lrem_done:

    # y[i] = alpha * sumA + beta * sumB
    # alpha in xmm2 (low 64 bits of ymm2), beta in xmm3
    vmulsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Store result
    vmovsd  %xmm0, (%r9,%rax,8)

    # Advance to next row
    add     %rdi, %rsi
    add     %rdi, %rdx
    inc     %rax
    cmp     %r10, %rax
    jl      .Louter

    vzeroupper
    ret

.size gesummv, .-gesummv
