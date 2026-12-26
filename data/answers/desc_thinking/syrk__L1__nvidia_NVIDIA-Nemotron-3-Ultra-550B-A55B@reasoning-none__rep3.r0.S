.section .rodata
.align 16
.mask4: .quad 0xFFFFFFFFFFFFFFFF, 0x00000000FFFFFFFF

.text
.align 16
.globl syrk
.type syrk, @function
syrk:
    # Function prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                # Align stack to 16 bytes

    # Argument mapping (System V AMD64 ABI):
    # %rdi = n (rows of A/C)
    # %rsi = m (cols of A)
    # %rdx = address of alpha (double)
    # %rcx = address of beta  (double)
    # %r8  = pointer to C (n x n)
    # %r9  = pointer to A (n x m)

    movq    %rdi, %r12              # %r12 = n
    movq    %rsi, %r13              # %r13 = m
    movq    %r8,  %r14              # %r14 = C
    movq    %r9,  %r15              # %r15 = A

    # Load scalar alpha
    vmovsd  (%rdx), %xmm1
    vbroadcastsd %xmm1, %ymm0       # %ymm0 = alpha (broadcast to 4 lanes)

    # Load scalar beta
    vmovsd  (%rcx), %xmm2
    vbroadcastsd %xmm2, %ymm1       # %ymm1 = beta (broadcast to 4 lanes)

    testq   %r13, %r13
    jle     .L_beta_only            # If m <= 0, only scale C by beta

    # Precompute strides
    leaq    (,%r13,8), %r8          # %r8 = m * 8 (row stride of A in bytes)
    leaq    (,%r12,8), %r9          # %r9 = n * 8 (row stride of C in bytes)

    xorq    %rax, %rax              # %rax = i (outer loop index)
.L_outer_loop:
    # --- Prefetch A[i] row for next iteration ---
    leaq    1(%rax), %r10
    cmpq    %r12, %r10
    jge     .L_no_prefetch_Ai
    leaq    (%r15,%r10,8), %r10     # Address of A[i+1] (r10 = A + (i+1)*m)
    prefetcht0 (%r10)
    prefetcht0 64(%r10)
    prefetcht0 128(%r10)
.L_no_prefetch_Ai:

    # Address of current row A[i] and C[i]
    leaq    (%r15,%rax,8), %r10     # %r10 = A + i*m (row pointer for A[i])
    leaq    (%r14,%rax,8), %r11     # %r11 = C + i*n (row pointer for C[i])

    xorq    %rbx, %rbx              # %rbx = j (inner loop index)
.L_inner_loop:
    # --- Prefetch A[j] row for next j ---
    leaq    1(%rbx), %rcx
    cmpq    %rax, %rcx
    jg      .L_no_prefetch_Aj
    leaq    (%r15,%rcx,8), %rcx     # Address of A[j+1]
    prefetcht0 (%rcx)
    prefetcht0 64(%rcx)
    prefetcht0 128(%rcx)
.L_no_prefetch_Aj:

    # Accumulators for 4 partial dot products (j, j+1, j+2, j+3)
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    # Pointers for vectorized k-loop
    movq    %r10, %rdx              # %rdx = ptr to A[i][k]
    leaq    (%r15,%rbx,8), %rcx     # %rcx = ptr to A[j][k]
    leaq    8(%r15,%rbx,8), %rsi    # %rsi = ptr to A[j+1][k]
    leaq    16(%r15,%rbx,8), %rdi   # %rdi = ptr to A[j+2][k]
    leaq    24(%r15,%rbx,8), %r8    # %r8  = ptr to A[j+3][k]

    movq    %r13, %r9               # %r9 = m (loop counter)
    shrq    $3, %r9                 # %r9 = m / 8 (iterations for 8 doubles)
    jz      .L_k_loop_rem_enter

    .align 16
.L_k_loop_8:
    # Load 4 doubles from A[i] (k, k+1, k+2, k+3)
    vmovupd (%rdx), %ymm6
    # Load 4 doubles from A[j]
    vmovupd (%rcx), %ymm7
    # Load 4 doubles from A[j+1]
    vmovupd (%rsi), %ymm8
    # Load 4 doubles from A[j+2]
    vmovupd (%rdi), %ymm9
    # Load 4 doubles from A[j+3]
    vmovupd (%r8),  %ymm10

    # FMA: acc += alpha * Ai * Aj
    vfmadd231pd %ymm6, %ymm7, %ymm2
    vfmadd231pd %ymm6, %ymm8, %ymm3
    vfmadd231pd %ymm6, %ymm9, %ymm4
    vfmadd231pd %ymm6, %ymm10, %ymm5

    # Load next 4 doubles (k+4 .. k+7)
    vmovupd 32(%rdx), %ymm6
    vmovupd 32(%rcx), %ymm7
    vmovupd 32(%rsi), %ymm8
    vmovupd 32(%rdi), %ymm9
    vmovupd 32(%r8),  %ymm10

    vfmadd231pd %ymm6, %ymm7, %ymm2
    vfmadd231pd %ymm6, %ymm8, %ymm3
    vfmadd231pd %ymm6, %ymm9, %ymm4
    vfmadd231pd %ymm6, %ymm10, %ymm5

    addq    $64, %rdx
    addq    $64, %rcx
    addq    $64, %rsi
    addq    $64, %rdi
    addq    $64, %r8
    decq    %r9
    jnz     .L_k_loop_8

.L_k_loop_rem_enter:
    movq    %r13, %r9
    andq    $7, %r9                 # %r9 = m % 8
    jz      .L_k_loop_done

    .align 16
.L_k_loop_1:
    vmovsd  (%rdx), %xmm6
    vbroadcastsd %xmm6, %ymm6
    vmovsd  (%rcx), %xmm7
    vbroadcastsd %xmm7, %ymm7
    vmovsd  (%rsi), %xmm8
    vbroadcastsd %xmm8, %ymm8
    vmovsd  (%rdi), %xmm9
    vbroadcastsd %xmm9, %ymm9
    vmovsd  (%r8),  %xmm10
    vbroadcastsd %xmm10, %ymm10

    vfmadd231pd %ymm6, %ymm7, %ymm2
    vfmadd231pd %ymm6, %ymm8, %ymm3
    vfmadd231pd %ymm6, %ymm9, %ymm4
    vfmadd231pd %ymm6, %ymm10, %ymm5

    addq    $8, %rdx
    addq    $8, %rcx
    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %r8
    decq    %r9
    jnz     .L_k_loop_1

.L_k_loop_done:
    # Horizontal sum of each ymm accumulator -> scalar
    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vperm2f128 $1, %ymm2, %ymm2, %ymm6
    vaddsd  %xmm6, %xmm2, %xmm2

    vhaddpd %ymm3, %ymm3, %ymm3
    vhaddpd %ymm3, %ymm3, %ymm3
    vperm2f128 $1, %ymm3, %ymm3, %ymm6
    vaddsd  %xmm6, %xmm3, %xmm3

    vhaddpd %ymm4, %ymm4, %ymm4
    vhaddpd %ymm4, %ymm4, %ymm4
    vperm2f128 $1, %ymm4, %ymm4, %ymm6
    vaddsd  %xmm6, %xmm4, %xmm4

    vhaddpd %ymm5, %ymm5, %ymm5
    vhaddpd %ymm5, %ymm5, %ymm5
    vperm2f128 $1, %ymm5, %ymm5, %ymm6
    vaddsd  %xmm6, %xmm5, %xmm5

    # Update C[i][j .. j+3] = beta*C + acc
    # Load C values
    vmovupd (%r11,%rbx,8), %ymm6

    # Compute beta * C
    vmulpd  %ymm1, %ymm6, %ymm6

    # Prepare accumulator vector [acc0, acc1, acc2, acc3]
    vmovsd  %xmm2, %xmm7
    vmovsd  %xmm3, %xmm8
    vmovsd  %xmm4, %xmm9
    vmovsd  %xmm5, %xmm10
    vinsertf128 $1, %xmm8, %ymm7, %ymm7  # [acc0, acc1]
    vinsertf128 $1, %xmm10, %ymm9, %ymm9 # [acc2, acc3]
    vperm2f128  $0x20, %ymm7, %ymm9, %ymm7 # [acc0, acc1, acc2, acc3]

    # Add accumulator
    vaddpd  %ymm7, %ymm6, %ymm6

    # Handle boundary: if j+3 > i, mask out invalid lanes
    leaq    3(%rbx), %rdx
    cmpq    %rax, %rdx
    jle     .L_store_full
    # Need masking
    movq    %rax, %rdx
    subq    %rbx, %rdx                  # rdx = i - j (0, 1, 2)
    cmpq    $3, %rdx
    ja      .L_store_full               # Should not happen
    vmovupd .mask4(,%rdx,8), %ymm7
    vandpd  %ymm7, %ymm6, %ymm6         # Zero out invalid lanes
    vmovupd (%r11,%rbx,8), %ymm7        # Reload original C
    vandnpd %ymm7, %ymm7, %ymm8         # Keep original for invalid? No.
    # Better: Blend. But simpler: Load scalar, compute scalar for remainder.
    # Fallback to scalar for the last few elements of the row.
    jmp     .L_scalar_tail

.L_store_full:
    vmovupd %ymm6, (%r11,%rbx,8)
    addq    $4, %rbx
    cmpq    %rax, %rbx
    jle     .L_inner_loop
    jmp     .L_inner_done

.L_scalar_tail:
    # Compute remaining j = j, j+1, ... i scalar
    vzeroupper
.L_scalar_loop:
    cmpq    %rax, %rbx
    jg      .L_inner_done
    # Dot product A[i] * A[j]
    movq    %r10, %rdx
    leaq    (%r15,%rbx,8), %rcx
    movq    %r13, %r9
    vxorpd  %xmm2, %xmm2, %xmm2
    .align 16
.L_dot_scalar:
    vmovsd  (%rdx), %xmm3
    vmulsd  (%rcx), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %rdx
    addq    $8, %rcx
    decq    %r9
    jnz     .L_dot_scalar
    # Update C[i][j]
    vmovsd  (%r11,%rbx,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3         # beta * C
    vmulsd  %xmm0, %xmm2, %xmm2         # alpha * dot
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11,%rbx,8)
    incq    %rbx
    jmp     .L_scalar_loop

.L_inner_done:
    incq    %rax
    cmpq    %r12, %rax
    jl      .L_outer_loop

    jmp     .L_epilogue

.L_beta_only:
    # Only scale lower triangle of C by beta
    vmovsd  (%rcx), %xmm0               # beta
    xorq    %rax, %rax                  # i
.L_beta_outer:
    xorq    %rbx, %rbx                  # j
.L_beta_inner:
    cmpq    %rax, %rbx
    jg      .L_beta_inner_done
    vmovsd  (%r14,%rax,8), %xmm1        # C[i*n + j]? Wait, C is row major. C + i*n + j.
    leaq    (%r14,%rax,8), %rcx
    vmovsd  (%rcx,%rbx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rbx,8)
    incq    %rbx
    jmp     .L_beta_inner
.L_beta_inner_done:
    incq    %rax
    cmpq    %r12, %rax
    jl      .L_beta_outer

.L_epilogue:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
