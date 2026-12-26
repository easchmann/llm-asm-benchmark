.section .rodata
.LC1_3:
    .double 0.33333333333333331483   # 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
.p2align 4
jacobi1d:
    # Load constant 1/3 into ymm0 (broadcast to all 4 lanes)
    vmovsd .LC1_3(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Return early if tsteps == 0 (though tsteps >= 1 per spec)
    test %rdi, %rdi
    jz .L_end

.L_outer:
    # ---------------------------------------------------------
    # First pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # ---------------------------------------------------------
    # Compute n-2, vector_count = (n-2)/4, remainder = (n-2)%4
    mov %rsi, %rax            # n
    sub $2, %rax              # n-2
    mov %rax, %r8             # r8 = n-2
    mov %rax, %r9
    shr $2, %r9               # r9 = vector_count
    and $3, %r8               # r8 = remainder

    # Pointers for vector loop: r10 = &A[1], r11 = &B[1]
    lea 8(%rdx), %r10
    lea 8(%rcx), %r11

    # Vectorized loop (process 4 doubles per iteration)
    test %r9, %r9
    jz .L_scalar1
.L_vec1:
    vmovupd -8(%r10), %ymm1        # A[i-1]
    vmovupd (%r10), %ymm2          # A[i]
    vmovupd 8(%r10), %ymm3         # A[i+1]
    vaddpd %ymm2, %ymm1, %ymm1     # ymm1 = A[i-1] + A[i]
    vaddpd %ymm3, %ymm1, %ymm1     # ymm1 = A[i-1] + A[i] + A[i+1]
    vmulpd %ymm0, %ymm1, %ymm1     # ymm1 = ymm1 * (1/3)
    vmovupd %ymm1, (%r11)          # store to B[i]
    add $32, %r10                  # advance by 4 doubles (32 bytes)
    add $32, %r11
    dec %r9
    jnz .L_vec1

.L_scalar1:
    # Scalar loop for remainder elements
    test %r8, %r8
    jz .L_pass1_done
.L_scalar_loop1:
    vmovsd -8(%r10), %xmm1
    vmovsd (%r10), %xmm2
    vmovsd 8(%r10), %xmm3
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r11)
    add $8, %r10
    add $8, %r11
    dec %r8
    jnz .L_scalar_loop1
.L_pass1_done:

    # ---------------------------------------------------------
    # Second pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    # ---------------------------------------------------------
    # Recompute loop counts (same n)
    mov %rsi, %rax
    sub $2, %rax
    mov %rax, %r8
    mov %rax, %r9
    shr $2, %r9
    and $3, %r8

    # Pointers: r10 = &B[1] (source), r11 = &A[1] (dest)
    lea 8(%rcx), %r10
    lea 8(%rdx), %r11

    test %r9, %r9
    jz .L_scalar2
.L_vec2:
    vmovupd -8(%r10), %ymm1
    vmovupd (%r10), %ymm2
    vmovupd 8(%r10), %ymm3
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11)
    add $32, %r10
    add $32, %r11
    dec %r9
    jnz .L_vec2

.L_scalar2:
    test %r8, %r8
    jz .L_pass2_done
.L_scalar_loop2:
    vmovsd -8(%r10), %xmm1
    vmovsd (%r10), %xmm2
    vmovsd 8(%r10), %xmm3
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r11)
    add $8, %r10
    add $8, %r11
    dec %r8
    jnz .L_scalar_loop2
.L_pass2_done:

    # Next time step
    dec %rdi
    jnz .L_outer

.L_end:
    ret
.size jacobi1d, .-jacobi1d
