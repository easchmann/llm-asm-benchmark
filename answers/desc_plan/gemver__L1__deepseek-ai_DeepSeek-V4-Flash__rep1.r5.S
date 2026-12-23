.globl gemver
.type gemver, @function

gemver:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp            # local storage: 4 pointers + alignment

    # Store original arguments
    movq %rdi, %rbx           # n
    movq %rsi, %rbp           # A
    movq %rdx, %r12           # u1
    movq %rcx, %r13           # v1
    movq %r8,  %r14           # u2
    movq %r9,  %r15           # v2
    
    # Stack arguments: after 6 pushes (48 bytes) + sub 64 = 112 bytes from original rsp
    # Original stack at entry: [rsp] = return address, [rsp+8] = w, [rsp+16] = x, [rsp+24] = y, [rsp+32] = z
    # After pushes: rsp = original_rsp - 48 - 64 = original_rsp - 112
    # So original stack arg at original_rsp+8 is now at current rsp + 120
    # Let's just use relative to rbp (saved original rsp)
    
    # Store w, x, y, z pointers in local stack slots
    movq 120(%rsp), %rax      # w
    movq %rax, 0(%rsp)
    movq 128(%rsp), %rax      # x
    movq %rax, 8(%rsp)
    movq 136(%rsp), %rax      # y
    movq %rax, 16(%rsp)
    movq 144(%rsp), %rax      # z
    movq %rax, 24(%rsp)
    
    # Preserve alpha and beta
    vmovapd %xmm0, %xmm14     # alpha
    vmovapd %xmm1, %xmm15     # beta

    # ------------------------------------------------------------
    # Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ------------------------------------------------------------
    xorq %r8, %r8             # i = 0
.Lloop1_i:
    cmpq %rbx, %r8
    jge .Lloop1_done

    # Load u1[i], u2[i] into scalar registers and broadcast
    movsd (%r12,%r8,8), %xmm0   # u1[i]
    movsd (%r14,%r8,8), %xmm1   # u2[i]
    vbroadcastsd %xmm0, %ymm2   # broadcast u1[i]
    vbroadcastsd %xmm1, %ymm3   # broadcast u2[i]

    # Compute row pointer: A + i*n*8
    movq %r8, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq %rbp, %rax           # row_ptr = A + i*n*8
    
    xorq %r9, %r9             # j = 0
    movq %r13, %r10           # v1 pointer
    movq %r15, %r11           # v2 pointer

.Lloop1_j:
    movq %rbx, %rdx
    subq %r9, %rdx
    cmpq $4, %rdx
    jl .Lloop1_remainder

    # Process 4 elements
    vmovupd (%r10), %ymm4
    vmovupd (%r11), %ymm5
    vmulpd %ymm2, %ymm4, %ymm4
    vmulpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm4, %ymm5, %ymm4
    vmovupd (%rax), %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rax)

    addq $32, %r10            # v1 pointer += 4
    addq $32, %r11            # v2 pointer += 4
    addq $32, %rax            # A pointer += 4
    addq $4, %r9
    jmp .Lloop1_j

.Lloop1_remainder:
    cmpq %rbx, %r9
    jge .Lloop1_next_i

    # Scalar: A = A + u1[i]*v1[j] + u2[i]*v2[j]
    movsd (%r10), %xmm4       # v1[j]
    movsd (%r11), %xmm5       # v2[j]
    vmulsd %xmm2, %xmm4, %xmm4
    vmulsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vaddsd (%rax), %xmm4, %xmm4
    movsd %xmm4, (%rax)

    addq $8, %r10
    addq $8, %r11
    addq $8, %rax
    incq %r9
    jmp .Lloop1_remainder

.Lloop1_next_i:
    incq %r8
    jmp .Lloop1_i

.Lloop1_done:

    # ------------------------------------------------------------
    # Loop 2: x[i] += beta * sum_j A[j][i] * y[j]  (column access)
    # ------------------------------------------------------------
    xorq %r8, %r8             # i = 0
    movq 8(%rsp), %r9         # x pointer
    movq 16(%rsp), %r10       # y pointer
    
.Lloop2_i:
    cmpq %rbx, %r8
    jge .Lloop2_done

    vxorpd %xmm0, %xmm0, %xmm0   # sum = 0
    xorq %r11, %r11           # j = 0
    
.Lloop2_j:
    cmpq %rbx, %r11
    jge .Lloop2_next

    # A[j*n + i] - column access
    movq %r11, %rax
    imulq %rbx, %rax
    addq %r8, %rax
    movsd (%rbp,%rax,8), %xmm1   # A[j*n+i]
    
    # y[j]
    movsd (%r10,%r11,8), %xmm2
    
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    incq %r11
    jmp .Lloop2_j

.Lloop2_next:
    # x[i] += beta * sum
    vmulsd %xmm15, %xmm0, %xmm0
    vaddsd (%r9,%r8,8), %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%r8,8)
    
    incq %r8
    jmp .Lloop2_i

.Lloop2_done:

    # ------------------------------------------------------------
    # Loop 3: x[i] += z[i]
    # ------------------------------------------------------------
    movq 8(%rsp), %rax        # x pointer
    movq 24(%rsp), %rdx       # z pointer
    xorq %r8, %r8             # i = 0
    
.Lloop3:
    cmpq %rbx, %r8
    jge .Lloop3_done
    
    movq %rbx, %r9
    subq %r8, %r9
    cmpq $4, %r9
    jl .Lloop3_scalar

    vmovupd (%rax,%r8,8), %ymm0
    vmovupd (%rdx,%r8,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%r8,8)
    addq $4, %r8
    jmp .Lloop3

.Lloop3_scalar:
    cmpq %rbx, %r8
    jge .Lloop3_done
    
    movsd (%rax,%r8,8), %xmm0
    movsd (%rdx,%r8,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    movsd %xmm0, (%rax,%r8,8)
    incq %r8
    jmp .Lloop3_scalar

.Lloop3_done:

    # ------------------------------------------------------------
    # Loop 4: w[i] += alpha * sum_j A[i][j] * x[j]  (row access)
    # ------------------------------------------------------------
    movq 0(%rsp), %r9         # w pointer
    movq 8(%rsp), %r10        # x pointer
    xorq %r8, %r8             # i = 0
    
.Lloop4_i:
    cmpq %rbx, %r8
    jge .Lloop4_done

    # Compute row pointer: A + i*n*8
    movq %r8, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq %rbp, %rax           # row_ptr = A[i]
    
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %r11, %r11           # j = 0
    
.Lloop4_j:
    movq %rbx, %rdx
    subq %r11, %rdx
    cmpq $4, %rdx
    jl .Lloop4_remainder

    vmovupd (%rax,%r11,8), %ymm1
    vmovupd (%r10,%r11,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    
    addq $4, %r11
    jmp .Lloop4_j

.Lloop4_remainder:
    cmpq %rbx, %r11
    jge .Lloop4_next_sum
    
    movsd (%rax,%r11,8), %xmm1
    movsd (%r10,%r11,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    incq %r11
    jmp .Lloop4_remainder

.Lloop4_next_sum:
    # Horizontal add ymm0 (4 doubles) -> scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    
    # w[i] += alpha * sum
    movsd (%r9,%r8,8), %xmm1
    vmulsd %xmm14, %xmm0, %xmm0
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%r8,8)
    
    incq %r8
    jmp .Lloop4_i

.Lloop4_done:

    # restore callee-saved
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size gemver, .-gemver
