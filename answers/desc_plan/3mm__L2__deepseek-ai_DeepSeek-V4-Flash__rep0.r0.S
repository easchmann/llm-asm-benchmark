.text
.globl mm3
.type mm3, @function

mm3:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # Stack: 8(%rsp) = A, 16(%rsp) = B, 24(%rsp) = F, 32(%rsp) = C, 40(%rsp) = D, 48(%rsp) = G
    
    # Load additional arguments from stack
    movq 8(%rsp), %r10    # r10 = A
    movq 16(%rsp), %r11   # r11 = B
    movq 24(%rsp), %rbx   # rbx = F
    movq 32(%rsp), %r12   # r12 = C
    movq 40(%rsp), %r13   # r13 = D
    movq 48(%rsp), %r14   # r14 = G
    
    # Preserve arguments in callee-saved registers:
    # We'll use:
    # r15 = ni (preserved)
    # rbp = nj (preserved)
    # We need more registers, so we'll store sizes on stack
    
    movq %rdi, %r15       # r15 = ni
    movq %rsi, %rbp       # rbp = nj
    # rdx = nk, rcx = nl, r8 = nm — these will be used as loop counters
    
    # We'll allocate a small stack area for sizes we need to preserve
    subq $64, %rsp
    movq %r15, 0(%rsp)    # ni
    movq %rbp, 8(%rsp)    # nj
    movq %rdx, 16(%rsp)   # nk
    movq %rcx, 24(%rsp)   # nl
    movq %r8, 32(%rsp)    # nm
    movq %r10, 40(%rsp)   # A
    movq %r11, 48(%rsp)   # B
    movq %r12, 56(%rsp)   # C
    
    # Store remaining pointers to registers we saved earlier
    # rbx = F, r13 = D, r14 = G, r9 = E
    # We already have them.

    # ============================================================
    # Step 1: Compute E = A * B
    # E is ni x nj, A is ni x nk, B is nk x nj
    # ============================================================
    
    # Save original pointers since we'll overwrite them
    movq 40(%rsp), %r10   # A
    movq 48(%rsp), %r11   # B
    movq %r9, %r12        # E pointer
    
    # r15 = ni, rbp = nj, rdx = nk
    # We'll use:
    # rdi = i (outer loop)
    # rsi = j (middle loop, vectorized by 4)
    # rcx = k (inner loop)
    # rax = temporary
    
    movq %r15, %rdi       # i = 0
    xorq %rdi, %rdi
    
.L_E_outer_i:
    cmpq 0(%rsp), %rdi    # i < ni?
    jge .L_E_done
    
    # rsi = 0 (j)
    xorq %rsi, %rsi
    
.L_E_middle_j:
    cmpq 8(%rsp), %rsi    # j < nj?
    jge .L_E_next_i
    
    # Check if we can process 4 j's at once
    leaq 4(%rsi), %rax
    cmpq 8(%rsp), %rax    # j+4 <= nj?
    ja .L_E_scalar_j
    
    # Vectorized path: process j, j+1, j+2, j+3
    # E(i,j+0..3) = sum_k A(i,k) * B(k,j+0..3)
    
    vxorps %ymm0, %ymm0, %ymm0    # accumulator for 4 j's
    
    # rcx = 0 (k)
    xorq %rcx, %rcx
    
.L_E_vector_k:
    cmpq 16(%rsp), %rcx   # k < nk?
    jge .L_E_vector_done
    
    # Load A(i,k) as scalar
    # offset = (i*nk + k)*8
    movq %rdi, %rax
    imulq 16(%rsp), %rax  # i*nk
    addq %rcx, %rax
    leaq (%r10,%rax,8), %rax  # &A[i][k]
    vbroadcastsd (%rax), %ymm1  # broadcast A[i,k]
    
    # Load B(k,j+0..3)
    # offset = (k*nj + j)*8
    movq %rcx, %rax
    imulq 8(%rsp), %rax   # k*nj
    addq %rsi, %rax
    leaq (%r11,%rax,8), %rax  # &B[k][j]
    vmovupd (%rax), %ymm2     # load 4 doubles from B[k][j..j+3]
    
    vfmadd231pd %ymm1, %ymm2, %ymm0   # ymm0 += ymm1 * ymm2
    
    incq %rcx
    jmp .L_E_vector_k
    
.L_E_vector_done:
    # Store 4 results to E(i,j+0..3)
    movq %rdi, %rax
    imulq 8(%rsp), %rax   # i*nj
    addq %rsi, %rax
    leaq (%r12,%rax,8), %rax  # &E[i][j]
    vmovupd %ymm0, (%rax)
    
    addq $4, %rsi
    jmp .L_E_middle_j
    
.L_E_scalar_j:
    # Scalar path: process single j
    vxorpd %xmm0, %xmm0, %xmm0   # accumulator
    
    # rcx = 0 (k)
    xorq %rcx, %rcx
    
.L_E_scalar_k:
    cmpq 16(%rsp), %rcx   # k < nk?
    jge .L_E_scalar_done
    
    # Load A(i,k)
    movq %rdi, %rax
    imulq 16(%rsp), %rax
    addq %rcx, %rax
    leaq (%r10,%rax,8), %rax
    vmovsd (%rax), %xmm1
    
    # Load B(k,j)
    movq %rcx, %rax
    imulq 8(%rsp), %rax
    addq %rsi, %rax
    leaq (%r11,%rax,8), %rax
    vmovsd (%rax), %xmm2
    
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    incq %rcx
    jmp .L_E_scalar_k
    
.L_E_scalar_done:
    # Store to E(i,j)
    movq %rdi, %rax
    imulq 8(%rsp), %rax
    addq %rsi, %rax
    leaq (%r12,%rax,8), %rax
    vmovsd %xmm0, (%rax)
    
    incq %rsi
    jmp .L_E_middle_j
    
.L_E_next_i:
    incq %rdi
    jmp .L_E_outer_i

.L_E_done:
    
    # ============================================================
    # Step 2: Compute F = C * D
    # F is nj x nl, C is nj x nm, D is nm x nl
    # ============================================================
    
    # Load C pointer (saved in 56(%rsp))
    movq 56(%rsp), %r10   # C
    movq %r13, %r11       # D
    movq %rbx, %r12       # F pointer
    
    # rdi = i (outer loop, 0..nj-1)
    xorq %rdi, %rdi
    
.L_F_outer_i:
    cmpq 8(%rsp), %rdi    # i < nj?
    jge .L_F_done
    
    # rsi = 0 (j)
    xorq %rsi, %rsi
    
.L_F_middle_j:
    cmpq 24(%rsp), %rsi   # j < nl?
    jge .L_F_next_i
    
    # Check if we can process 4 j's at once
    leaq 4(%rsi), %rax
    cmpq 24(%rsp), %rax   # j+4 <= nl?
    ja .L_F_scalar_j
    
    # Vectorized path
    vxorps %ymm0, %ymm0, %ymm0   # accumulator
    
    # rcx = 0 (k)
    xorq %rcx, %rcx
    
.L_F_vector_k:
    cmpq 32(%rsp), %rcx   # k < nm?
    jge .L_F_vector_done
    
    # Load C(i,k)
    movq %rdi, %rax
    imulq 32(%rsp), %rax  # i*nm
    addq %rcx, %rax
    leaq (%r10,%rax,8), %rax
    vbroadcastsd (%rax), %ymm1
    
    # Load D(k,j+0..3)
    movq %rcx, %rax
    imulq 24(%rsp), %rax  # k*nl
    addq %rsi, %rax
    leaq (%r11,%rax,8), %rax
    vmovupd (%rax), %ymm2
    
    vfmadd231pd %ymm1, %ymm2, %ymm0
    
    incq %rcx
    jmp .L_F_vector_k
    
.L_F_vector_done:
    # Store to F(i,j+0..3)
    movq %rdi, %rax
    imulq 24(%rsp), %rax  # i*nl
    addq %rsi, %rax
    leaq (%r12,%rax,8), %rax
    vmovupd %ymm0, (%rax)
    
    addq $4, %rsi
    jmp .L_F_middle_j
    
.L_F_scalar_j:
    vxorpd %xmm0, %xmm0, %xmm0
    
    # rcx = 0 (k)
    xorq %rcx, %rcx
    
.L_F_scalar_k:
    cmpq 32(%rsp), %rcx   # k < nm?
    jge .L_F_scalar_done
    
    # Load C(i,k)
    movq %rdi, %rax
    imulq 32(%rsp), %rax
    addq %rcx, %rax
    leaq (%r10,%rax,8), %rax
    vmovsd (%rax), %xmm1
    
    # Load D(k,j)
    movq %rcx, %rax
    imulq 24(%rsp), %rax
    addq %rsi, %rax
    leaq (%r11,%rax,8), %rax
    vmovsd (%rax), %xmm2
    
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    incq %rcx
    jmp .L_F_scalar_k
    
.L_F_scalar_done:
    # Store to F(i,j)
    movq %rdi, %rax
    imulq 24(%rsp), %rax
    addq %rsi, %rax
    leaq (%r12,%rax,8), %rax
    vmovsd %xmm0, (%rax)
    
    incq %rsi
    jmp .L_F_middle_j
    
.L_F_next_i:
    incq %rdi
    jmp .L_F_outer_i

.L_F_done:

    # ============================================================
    # Step 3: Compute G = E * F
    # G is ni x nl, E is ni x nj, F is nj x nl
    # ============================================================
    
    # E pointer is in r9 (original), but we overwrote it. Let's reload.
    # We saved E nowhere, but r9 is still the original E pointer because
    # we didn't modify r9 during steps 1-2. We used r9 only to initialize r12.
    # So r9 still holds E.
    
    movq %r9, %r10        # E pointer
    movq %rbx, %r11       # F pointer
    movq %r14, %r12       # G pointer
    
    # rdi = i (outer loop, 0..ni-1)
    xorq %rdi, %rdi
    
.L_G_outer_i:
    cmpq 0(%rsp), %rdi    # i < ni?
    jge .L_G_done
    
    # rsi = 0 (j)
    xorq %rsi, %rsi
    
.L_G_middle_j:
    cmpq 24(%rsp), %rsi   # j < nl?
    jge .L_G_next_i
    
    # Check if we can process 4 j's at once
    leaq 4(%rsi), %rax
    cmpq 24(%rsp), %rax   # j+4 <= nl?
    ja .L_G_scalar_j
    
    # Vectorized path
    vxorps %ymm0, %ymm0, %ymm0   # accumulator
    
    # rcx = 0 (k)
    xorq %rcx, %rcx
    
.L_G_vector_k:
    cmpq 8(%rsp), %rcx    # k < nj?
    jge .L_G_vector_done
    
    # Load E(i,k)
    movq %rdi, %rax
    imulq 8(%rsp), %rax   # i*nj
    addq %rcx, %rax
    leaq (%r10,%rax,8), %rax
    vbroadcastsd (%rax), %ymm1
    
    # Load F(k,j+0..3)
    movq %rcx, %rax
    imulq 24(%rsp), %rax  # k*nl
    addq %rsi, %rax
    leaq (%r11,%rax,8), %rax
    vmovupd (%rax), %ymm2
    
    vfmadd231pd %ymm1, %ymm2, %ymm0
    
    incq %rcx
    jmp .L_G_vector_k
    
.L_G_vector_done:
    # Store to G(i,j+0..3)
    movq %rdi, %rax
    imulq 24(%rsp), %rax  # i*nl
    addq %rsi, %rax
    leaq (%r12,%rax,8), %rax
    vmovupd %ymm0, (%rax)
    
    addq $4, %rsi
    jmp .L_G_middle_j
    
.L_G_scalar_j:
    vxorpd %xmm0, %xmm0, %xmm0
    
    # rcx = 0 (k)
    xorq %rcx, %rcx
    
.L_G_scalar_k:
    cmpq 8(%rsp), %rcx    # k < nj?
    jge .L_G_scalar_done
    
    # Load E(i,k)
    movq %rdi, %rax
    imulq 8(%rsp), %rax
    addq %rcx, %rax
    leaq (%r10,%rax,8), %rax
    vmovsd (%rax), %xmm1
    
    # Load F(k,j)
    movq %rcx, %rax
    imulq 24(%rsp), %rax
    addq %rsi, %rax
    leaq (%r11,%rax,8), %rax
    vmovsd (%rax), %xmm2
    
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    
    incq %rcx
    jmp .L_G_scalar_k
    
.L_G_scalar_done:
    # Store to G(i,j)
    movq %rdi, %rax
    imulq 24(%rsp), %rax
    addq %rsi, %rax
    leaq (%r12,%rax,8), %rax
    vmovsd %xmm0, (%rax)
    
    incq %rsi
    jmp .L_G_middle_j
    
.L_G_next_i:
    incq %rdi
    jmp .L_G_outer_i

.L_G_done:

    # Restore stack and registers
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    
.size mm3, .-mm3
