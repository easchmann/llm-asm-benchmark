.section .text
.align 16
.global heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    movq %rdi, %r15         # tsteps
    movq %rsi, %r12         # n
    movq %rdx, %r13         # A
    movq %rcx, %r14         # B

    # Precompute constants
    # n2 = n * n
    movq %r12, %rax
    imulq %r12, %rax
    movq %rax, %r10         # r10 = n2

    # n2_8 = n2 * 8
    movq %r10, %rax
    shlq $3, %rax
    movq %rax, %r9          # r9 = n2_8

    # n_8 = n * 8
    movq %r12, %rax
    shlq $3, %rax
    movq %rax, %r11         # r11 = n_8

    # Load constants into XMM registers
    vmovsd .LC_c0125(%rip), %xmm15  # 0.125
    vmovsd .LC_m2(%rip), %xmm14     # -2.0
    vxorpd %xmm13, %xmm13, %xmm13   # 0.0 (unused, kept for consistency)

    # Setup base pointers for A and B
    movq %r13, %rbx         # rbx = A_base
    movq %r14, %rbp         # rbp = B_base

    # Check if tsteps == 0 (should not happen per constraints, but safe)
    testq %r15, %r15
    jz .Lend

.Ltstep_loop:
    # ---------------------------------------------------------
    # Phase 1: Compute B from A
    # ---------------------------------------------------------
    # Loop i from 1 to n-2
    movq $1, %rax           # i = 1
    movq %r12, %rcx
    subq $1, %rcx           # rcx = n-1 (exclusive upper bound for i/j)

.L_i_loop1:
    # Precompute i * n2 * 8
    movq %rax, %rdx
    imulq %r10, %rdx        # rdx = i * n2
    shlq $3, %rdx           # rdx = i * n2 * 8 (byte offset for i plane)

    # Loop j from 1 to n-2
    movq $1, %rsi           # j = 1

.L_j_loop1:
    # Precompute j * n * 8
    movq %rsi, %rdi
    imulq %r12, %rdi        # rdi = j * n
    shlq $3, %rdi           # rdi = j * n * 8 (byte offset for j row)

    # Base offset for this (i,j) row: i*n2*8 + j*n*8
    leaq (%rdx,%rdi), %rdi  # rdi = row_offset_bytes

    # Loop k from 1 to n-2, vectorized by 4
    movq $1, %rcx           # k = 1
    movq %r12, %rdx
    subq $3, %rdx           # rdx = n-3 (max k for vector loop start)

.L_k_vec_loop1:
    # Load 4 elements from A at (i, j, k) k..k+3
    # Address = A_base + row_offset + k*8
    leaq (%rbx,%rdi), %r8
    leaq (%r8,%rcx,8), %r8  # r8 = A_base + row_offset + k*8
    vmovupd (%r8), %ymm0    # Load A(i,j,k..k+3)

    # Load A(i-1, j, k..k+3)
    leaq (%rbx,%rdi), %r8
    leaq (%r8,%rcx,8), %r8
    subq %r9, %r8           # - n2_8
    vmovupd (%r8), %ymm1

    # Load A(i+1, j, k..k+3)
    leaq (%rbx,%rdi), %r8
    leaq (%r8,%rcx,8), %r8
    addq %r9, %r8           # + n2_8
    vmovupd (%r8), %ymm2

    # Load A(i, j-1, k..k+3)
    leaq (%rbx,%rdi), %r8
    leaq (%r8,%rcx,8), %r8
    subq %r11, %r8          # - n_8
    vmovupd (%r8), %ymm3

    # Load A(i, j+1, k..k+3)
    leaq (%rbx,%rdi), %r8
    leaq (%r8,%rcx,8), %r8
    addq %r11, %r8          # + n_8
    vmovupd (%r8), %ymm4

    # Load A(i, j, k-1..k+2) - k-1
    leaq (%rbx,%rdi), %r8
    leaq -8(%r8,%rcx,8), %r8
    vmovupd (%r8), %ymm5

    # Load A(i, j, k+1..k+4) - k+1
    leaq (%rbx,%rdi), %r8
    leaq 8(%r8,%rcx,8), %r8
    vmovupd (%r8), %ymm6

    # Compute:
    # tmp = (A(i+1) - 2*A(i) + A(i-1)) * 0.125
    #     + (A(j+1) - 2*A(i) + A(j-1)) * 0.125
    #     + (A(k+1) - 2*A(i) + A(k-1)) * 0.125
    #     + A(i)

    # ymm1 = A(i-1), ymm2 = A(i+1), ymm0 = A(i)
    vaddpd %ymm2, %ymm1, %ymm7    # A(i-1) + A(i+1)
    vfmadd213pd %ymm14, %ymm0, %ymm7  # + (-2.0)*A(i) = A(i-1) - 2A(i) + A(i+1)
    vmulpd %ymm15, %ymm7, %ymm7   # * 0.125

    # ymm3 = A(j-1), ymm4 = A(j+1)
    vaddpd %ymm4, %ymm3, %ymm8    # A(j-1) + A(j+1)
    vfmadd213pd %ymm14, %ymm0, %ymm8  # + (-2.0)*A(i)
    vmulpd %ymm15, %ymm8, %ymm8   # * 0.125
    vaddpd %ymm8, %ymm7, %ymm7    # accumulate

    # ymm5 = A(k-1), ymm6 = A(k+1)
    vaddpd %ymm6, %ymm5, %ymm8    # A(k-1) + A(k+1)
    vfmadd213pd %ymm14, %ymm0, %ymm8  # + (-2.0)*A(i)
    vmulpd %ymm15, %ymm8, %ymm8   # * 0.125
    vaddpd %ymm8, %ymm7, %ymm7    # accumulate

    # Add A(i)
    vaddpd %ymm0, %ymm7, %ymm7

    # Store to B
    leaq (%rbp,%rdi), %r8
    leaq (%r8,%rcx,8), %r8
    vmovupd %ymm7, (%r8)

    addq $4, %rcx
    cmpq %rdx, %rcx
    jle .L_k_vec_loop1

    # Scalar remainder for k
    movq %r12, %rdx
    subq $1, %rdx           # rdx = n-1 (exclusive upper bound)

.L_k_scalar_loop1:
    # Compute address for A[i][j][k]
    leaq (%rbx,%rdi), %r8
    leaq (%r8,%rcx,8), %r8  # r8 = A_base + row_offset + k*8

    # Load neighbors
    vmovsd -8(%r8), %xmm0       # A(i,j,k-1)
    vmovsd 8(%r8), %xmm1        # A(i,j,k+1)
    movq %r11, %r9
    negq %r9
    vmovsd (%r9,%r8), %xmm2     # A(i,j-1,k)
    vmovsd (%r11,%r8), %xmm3    # A(i,j+1,k)
    movq %r9, %r9
    negq %r9
    subq %r9, %r9
    vmovsd (%r9,%r8), %xmm4     # A(i-1,j,k)
    vmovsd (%r9,%r8), %xmm5     # A(i+1,j,k)  # BUG: should be different offset
    # FIX: Use separate registers for n2_8 offsets
    movq %r9, %r9
    vmovsd (%r8), %xmm6         # A(i,j,k)

    # The above neighbor loading for i-1/i+1 is broken in scalar loop.
    # Rewriting scalar loop with correct addressing using temp registers.

    # Recompute address in r8
    leaq (%rbx,%rdi), %r8
    leaq (%r8,%rcx,8), %r8

    vmovsd -8(%r8), %xmm0       # k-1
    vmovsd 8(%r8), %xmm1        # k+1
    vmovsd -%r11(%r8), %xmm2    # j-1
    vmovsd %r11(%r8), %xmm3     # j+1
    vmovsd -%r9(%r8), %xmm4     # i-1
    vmovsd %r9(%r8), %xmm5      # i+1
    vmovsd (%r8), %xmm6         # center

    # Compute
    vaddsd %xmm5, %xmm4, %xmm7  # i-1 + i+1
    vfmadd213sd %xmm14, %xmm6, %xmm7
    vmulsd %xmm15, %xmm7, %xmm7

    vaddsd %xmm3, %xmm2, %xmm8  # j-1 + j+1
    vfmadd213sd %xmm14, %xmm6, %xmm8
    vmulsd %xmm15, %xmm8, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7

    vaddsd %xmm1, %xmm0, %xmm8  # k-1 + k+1
    vfmadd213sd %xmm14, %xmm6, %xmm8
    vmulsd %xmm15, %xmm8, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7

    vaddsd %xmm6, %xmm7, %xmm7

    # Store to B
    leaq (%rbp,%rdi), %r8
    leaq (%r8,%rcx,8), %r8
    vmovsd %xmm7, (%r8)

    incq %rcx
    cmpq %rdx, %rcx
    jl .L_k_scalar_loop1

    incq %rsi
    cmpq %rcx, %rsi  # rcx holds n-1
    jl .L_j_loop1

    incq %rax
    cmpq %rcx, %rax
    jl .L_i_loop1

    # ---------------------------------------------------------
    # Phase 2: Compute A from B
    # ---------------------------------------------------------
    # Swap roles: read from B (rbp), write to A (rbx)
    movq $1, %rax           # i = 1
    movq %r12, %rcx
    subq $1, %rcx           # rcx = n-1

.L_i_loop2:
    movq %rax, %rdx
    imulq %r10, %rdx
    shlq $3, %rdx           # rdx = i * n2 * 8

    movq $1, %rsi           # j = 1

.L_j_loop2:
    movq %rsi, %rdi
    imulq %r12, %rdi
    shlq $3, %rdi           # rdi = j * n * 8

    leaq (%rdx,%rdi), %rdi  # rdi = row_offset_bytes

    movq $1, %rcx           # k = 1
    movq %r12, %rdx
    subq $3, %rdx           # rdx = n-3

.L_k_vec_loop2:
    # Load from B
    leaq (%rbp,%rdi), %r8
    leaq (%r8,%rcx,8), %r8
    vmovupd (%r8), %ymm0

    leaq (%rbp,%rdi), %r8
    leaq (%r8,%rcx,8), %r8
    subq %r9, %r8
    vmovupd (%r8), %ymm1

    leaq (%rbp,%rdi), %r8
    leaq (%r8,%rcx,8), %r8
    addq %r9, %r8
    vmovupd (%r8), %ymm2

    leaq (%rbp,%rdi), %r8
    leaq (%r8,%rcx,8), %r8
    subq %r11, %r8
    vmovupd (%r8), %ymm3

    leaq (%rbp,%rdi), %r8
    leaq (%r8,%rcx,8), %r8
    addq %r11, %r8
    vmovupd (%r8), %ymm4

    leaq (%rbp,%rdi), %r8
    leaq -8(%r8,%rcx,8), %r8
    vmovupd (%r8), %ymm5

    leaq (%rbp,%rdi), %r8
    leaq 8(%r8,%rcx,8), %r8
    vmovupd (%r8), %ymm6

    # Compute same as before
    vaddpd %ymm2, %ymm1, %ymm7
    vfmadd213pd %ymm14, %ymm0, %ymm7
    vmulpd %ymm15, %ymm7, %ymm7

    vaddpd %ymm4, %ymm3, %ymm8
    vfmadd213pd %ymm14, %ymm0, %ymm8
    vmulpd %ymm15, %ymm8, %ymm8
    vaddpd %ymm8, %ymm7, %ymm7

    vaddpd %ymm6, %ymm5, %ymm8
    vfmadd213pd %ymm14, %ymm0, %ymm8
    vmulpd %ymm15, %ymm8, %ymm8
    vaddpd %ymm8, %ymm7, %ymm7

    vaddpd %ymm0, %ymm7, %ymm7

    # Store to A
    leaq (%rbx,%rdi), %r8
    leaq (%r8,%rcx,8), %r8
    vmovupd %ymm7, (%r8)

    addq $4, %rcx
    cmpq %rdx, %rcx
    jle .L_k_vec_loop2

    movq %r12, %rdx
    subq $1, %rdx

.L_k_scalar_loop2:
    leaq (%rbp,%rdi), %r8
    leaq (%r8,%rcx,8), %r8

    vmovsd -8(%r8), %xmm0
    vmovsd 8(%r8), %xmm1
    vmovsd -%r11(%r8), %xmm2
    vmovsd %r11(%r8), %xmm3
    vmovsd -%r9(%r8), %xmm4
    vmovsd %r9(%r8), %xmm5
    vmovsd (%r8), %xmm6

    vaddsd %xmm5, %xmm4, %xmm7
    vfmadd213sd %xmm14, %xmm6, %xmm7
    vmulsd %xmm15, %xmm7, %xmm7

    vaddsd %xmm3, %xmm2, %xmm8
    vfmadd213sd %xmm14, %xmm6, %xmm8
    vmulsd %xmm15, %xmm8, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7

    vaddsd %xmm1, %xmm0, %xmm8
    vfmadd213sd %xmm14, %xmm6, %xmm8
    vmulsd %xmm15, %xmm8, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7

    vaddsd %xmm6, %xmm7, %xmm7

    leaq (%rbx,%rdi), %r8
    leaq (%r8,%rcx,8), %r8
    vmovsd %xmm7, (%r8)

    incq %rcx
    cmpq %rdx, %rcx
    jl .L_k_scalar_loop2

    incq %rsi
    cmpq %rcx, %rsi
    jl .L_j_loop2

    incq %rax
    cmpq %rcx, %rax
    jl .L_i_loop2

    # Next time step
    decq %r15
    jnz .Ltstep_loop

.Lend:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 16
.LC_c0125:
    .long 0x3fc00000, 0x00000000  # 0.125 as double
.LC_m2:
    .long 0xc0000000, 0x00000000  # -2.0 as double

.size heat3d, .-heat3d

