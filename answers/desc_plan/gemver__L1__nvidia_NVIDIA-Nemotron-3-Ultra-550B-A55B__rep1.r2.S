.section .text
.globl gemver
.type gemver, @function
gemver:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments into callee-saved registers
    movq %rdi, %rbx       # n
    movq %rsi, %r12       # A
    movq %rdx, %r13       # u1
    movq %rcx, %r14       # v1
    movq %r8, %r15        # u2
    movq %r9, %rbp        # v2

    # Broadcast alpha and beta to full YMM registers
    vbroadcastsd %xmm1, %ymm1       # beta
    vbroadcastsd %xmm0, %ymm2       # alpha
    vmovapd %xmm0, %xmm2            # keep scalar alpha in xmm2

    # Compute vector loop limit: vlim = n & -4
    movq %rbx, %r10
    andq $-4, %r10

    # ============================================================
    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    xorq %rax, %rax           # i = 0
    movq %r12, %rdi           # row pointer = A
.L_phase1_outer:
    # Load u1[i] and u2[i], broadcast to YMM
    vmovsd (%r13,%rax,8), %xmm3
    vbroadcastsd %xmm3, %ymm3
    vmovsd (%r15,%rax,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Vectorized inner loop (j = 0, 4, 8, ... < vlim)
    xorq %rcx, %rcx
.L_phase1_inner_vec:
    cmpq %r10, %rcx
    jge .L_phase1_inner_vec_done
    vmovupd (%r14,%rcx,8), %ymm5      # v1[j:j+3]
    vmovupd (%rbp,%rcx,8), %ymm6      # v2[j:j+3]
    vmulpd %ymm3, %ymm5, %ymm5        # u1[i] * v1
    vmulpd %ymm4, %ymm6, %ymm6        # u2[i] * v2
    vaddpd %ymm6, %ymm5, %ymm5        # combined rank-1 updates
    vmovupd (%rdi,%rcx,8), %ymm6      # load A[i][j:j+3]
    vaddpd %ymm5, %ymm6, %ymm6        # A += update
    vmovupd %ymm6, (%rdi,%rcx,8)      # store back
    addq $4, %rcx
    jmp .L_phase1_inner_vec
.L_phase1_inner_vec_done:

    # Scalar cleanup for remaining j (vlim .. n-1)
    movq %r10, %rcx
.L_phase1_inner_scalar:
    cmpq %rbx, %rcx
    jge .L_phase1_inner_scalar_done
    vmovsd (%r14,%rcx,8), %xmm5
    vmovsd (%rbp,%rcx,8), %xmm6
    vmulsd %xmm3, %xmm5, %xmm5
    vmulsd %xmm4, %xmm6, %xmm6
    vaddsd %xmm6, %xmm5, %xmm5
    vmovsd (%rdi,%rcx,8), %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%rdi,%rcx,8)
    incq %rcx
    jmp .L_phase1_inner_scalar
.L_phase1_inner_scalar_done:

    # Advance to next row
    addq $1, %rax
    leaq (%rdi,%rbx,8), %rdi          # row += n*8
    cmpq %rbx, %rax
    jl .L_phase1_outer

    # ============================================================
    # Phase 2: x += beta * A^T * y + z
    # Reordered as: for each row j, x += (beta*y[j]) * A[j][:]
    # ============================================================
    movq 72(%rsp), %rdx       # y
    movq 64(%rsp), %rcx       # x
    movq 80(%rsp), %r8        # z

    xorq %rax, %rax           # j = 0
    movq %r12, %rdi           # row pointer = A
.L_phase2_outer:
    vmovsd (%rdx,%rax,8), %xmm3       # y[j]
    vmulsd %xmm1, %xmm3, %xmm3        # beta * y[j]
    vbroadcastsd %xmm3, %ymm3

    xorq %rsi, %rsi           # i = 0
.L_phase2_inner_vec:
    cmpq %r10, %rsi
    jge .L_phase2_inner_vec_done
    vmovupd (%rcx,%rsi,8), %ymm4      # x[i:i+3]
    vmovupd (%rdi,%rsi,8), %ymm5      # A[j][i:i+3]
    vmulpd %ymm3, %ymm5, %ymm5        # scale row by beta*y[j]
    vaddpd %ymm5, %ymm4, %ymm4        # x += scaled row
    vmovupd %ymm4, (%rcx,%rsi,8)
    addq $4, %rsi
    jmp .L_phase2_inner_vec
.L_phase2_inner_vec_done:

    movq %r10, %rsi
.L_phase2_inner_scalar:
    cmpq %rbx, %rsi
    jge .L_phase2_inner_scalar_done
    vmovsd (%rcx,%rsi,8), %xmm4
    vmovsd (%rdi,%rsi,8), %xmm5
    vmulsd %xmm3, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx,%rsi,8)
    incq %rsi
    jmp .L_phase2_inner_scalar
.L_phase2_inner_scalar_done:

    addq $1, %rax
    leaq (%rdi,%rbx,8), %rdi          # next row
    cmpq %rbx, %rax
    jl .L_phase2_outer

    # Add z to x (x += z)
    xorq %rax, %rax
.L_addz_vec:
    cmpq %r10, %rax
    jge .L_addz_scalar
    vmovupd (%rcx,%rax,8), %ymm4
    vmovupd (%r8,%rax,8), %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    addq $4, %rax
    jmp .L_addz_vec
.L_addz_scalar:
    cmpq %rbx, %rax
    jge .L_addz_done
    vmovsd (%rcx,%rax,8), %xmm4
    vmovsd (%r8,%rax,8), %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx,%rax,8)
    incq %rax
    jmp .L_addz_scalar
.L_addz_done:

    # ============================================================
    # Phase 3: w += alpha * A * x
    # ============================================================
    movq 56(%rsp), %rdi       # w
    movq 64(%rsp), %rsi       # x

    xorq %rax, %rax           # i = 0
    movq %r12, %rdx           # row pointer = A
.L_phase3_outer:
    vxorpd %ymm3, %ymm3, %ymm3        # vector accumulator = 0
    vxorpd %xmm4, %xmm4, %xmm4        # scalar accumulator = 0

    xorq %rcx, %rcx           # j = 0
.L_phase3_inner_vec:
    cmpq %r10, %rcx
    jge .L_phase3_inner_vec_done
    vmovupd (%rdx,%rcx,8), %ymm5      # A[i][j:j+3]
    vmovupd (%rsi,%rcx,8), %ymm6      # x[j:j+3]
    vmulpd %ymm6, %ymm5, %ymm5        # A * x
    vaddpd %ymm5, %ymm3, %ymm3        # accumulate
    addq $4, %rcx
    jmp .L_phase3_inner_vec
.L_phase3_inner_vec_done:

    movq %r10, %rcx
.L_phase3_inner_scalar:
    cmpq %rbx, %rcx
    jge .L_phase3_inner_scalar_done
    vmovsd (%rdx,%rcx,8), %xmm5
    vmovsd (%rsi,%rcx,8), %xmm6
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4        # accumulate scalar part into xmm4
    incq %rcx
    jmp .L_phase3_inner_scalar
.L_phase3_inner_scalar_done:

    # Horizontal sum of the 4 lanes in ymm3
    vhaddpd %ymm3, %ymm3, %ymm3       # [d0+d1, d0+d1, d2+d3, d2+d3]
    vextractf128 $1, %ymm3, %xmm5     # extract high 128 (d2+d3)
    vaddsd %xmm5, %xmm3, %xmm3        # xmm3[0] = d0+d1+d2+d3

    # Add scalar accumulator
    vaddsd %xmm4, %xmm3, %xmm3

    # Multiply by alpha
    vmulsd %xmm2, %xmm3, %xmm3

    # w[i] += alpha * dot
    vmovsd (%rdi,%rax,8), %xmm5
    vaddsd %xmm3, %xmm5, %xmm5
    vmovsd %xmm5, (%rdi,%rax,8)

    # Next row
    addq $1, %rax
    leaq (%rdx,%rbx,8), %rdx          # row += n*8
    cmpq %rbx, %rax
    jl .L_phase3_outer

    # Epilogue
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size gemver, .-gemver
