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
    
    # After pushing 6 registers, stack is at rsp-48
    # Stack arguments are now at:
    # 8(%rsp) = A, 16(%rsp) = B, 24(%rsp) = F, 32(%rsp) = C, 40(%rsp) = D, 48(%rsp) = G
    
    # Load additional arguments from stack
    movq 8(%rsp), %r10    # r10 = A
    movq 16(%rsp), %r11   # r11 = B
    movq 24(%rsp), %rbx   # rbx = F
    movq 32(%rsp), %r12   # r12 = C
    movq 40(%rsp), %r13   # r13 = D
    movq 48(%rsp), %r14   # r14 = G
    
    # Save pointers and sizes that we'll need later
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    movq %rdi, %r15       # r15 = ni
    movq %rsi, %rbp       # rbp = nj
    
    # Allocate stack space for saved values
    subq $64, %rsp
    
    # Save all needed values on stack
    movq %r15, 0(%rsp)    # ni
    movq %rbp, 8(%rsp)    # nj
    movq %rdx, 16(%rsp)   # nk
    movq %rcx, 24(%rsp)   # nl
    movq %r8, 32(%rsp)    # nm
    movq %r10, 40(%rsp)   # A
    movq %r11, 48(%rsp)   # B
    movq %r12, 56(%rsp)   # C
    movq %r9, 64(%rsp)    # E
    movq %rbx, 72(%rsp)   # F
    movq %r13, 80(%rsp)   # D
    movq %r14, 88(%rsp)   # G
    
    # ============================================================
    # Step 1: Compute E = A * B (ni x nk) * (nk x nj) = ni x nj
    # ============================================================
    movq 40(%rsp), %r10   # A
    movq 48(%rsp), %r11   # B
    movq 64(%rsp), %r12   # E
    
    # rdi = i (outer loop)
    xorq %rdi, %rdi
    
.L_E_outer_i:
    cmpq 0(%rsp), %rdi    # i < ni?
    jge .L_E_done
    
    # rsi = j (middle loop)
    xorq %rsi, %rsi
    
.L_E_middle_j:
    cmpq 8(%rsp), %rsi    # j < nj?
    jge .L_E_next_i
    
    # Check if we can process 4 j's at once
    leaq 4(%rsi), %rax
    cmpq 8(%rsp), %rax    # j+4 <= nj?
    ja .L_E_scalar_j
    
    # Vectorized path: process j, j+1, j+2, j+3
    vxorpd %ymm0, %ymm0, %ymm0    # accumulator for 4 j's
    
    # rcx = 0 (k)
    xorq %rcx, %rcx
    
.L_E_vector_k:
    cmpq 16(%rsp), %rcx   # k < nk?
    jge .L_E_vector_done
    
    # Load A(i,k)
    movq %rdi, %rax
    imulq 16(%rsp), %rax  # i*nk
    addq %rcx, %rax
    leaq (%r10,%rax,8), %rax  # &A[i][k]
    vbroadcastsd (%rax), %ymm1  # broadcast A[i,k]
    
    # Load B(k,j..j+3)
    movq %rcx, %rax
    imulq 8(%rsp), %rax   # k*nj
    addq %rsi, %rax
    leaq (%r11,%rax,8), %rax  # &B[k][j]
    vmovupd (%rax), %ymm2     # load 4 doubles
    
    vfmadd231pd %ymm2, %ymm1, %ymm0   # ymm0 += ymm2 * ymm1
    
    incq %rcx
    jmp .L_E_vector_k
    
.L_E_vector_done:
    # Store 4 results to E(i,j..j+3)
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
    # Step 2: Compute F = C * D (nj x nm) * (nm x nl) = nj x nl
    # ============================================================
    movq 56(%rsp), %r10   # C
    movq 80(%rsp), %r11   # D
    movq 72(%rsp), %r12   # F
    
    # rdi = i (outer loop, 0..nj-1)
    xorq %rdi, %rdi
    
.L_F_outer_i:
    cmpq 8(%rsp), %rdi    # i < nj?
    jge .L_F_done
    
    # rsi = j (middle loop, 0..nl-1)
    xorq %rsi, %rsi
    
.L_F_middle_j:
    cmpq 24(%rsp), %rsi   # j < nl?
    jge .L_F_next_i
    
    # Check if we can process 4 j's at once
    leaq 4(%rsi), %rax
    cmpq 24(%rsp), %rax   # j+4 <= nl?
    ja .L_F_scalar_j
    
    # Vectorized path
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator
    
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
    
    # Load D(k,j..j+3)
    movq %rcx, %rax
    imulq 24(%rsp), %rax  # k*nl
    addq %rsi, %rax
    leaq (%r11,%rax,8), %rax
    vmovupd (%rax), %ymm2
    
    vfmadd231pd %ymm2, %ymm1, %ymm0   # ymm0 += ymm2 * ymm1
    
    incq %rcx
    jmp .L_F_vector_k
    
.L_F_vector_done:
    # Store to F(i,j..j+3)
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
    # Step 3: Compute G = E * F (ni x nj) * (nj x nl) = ni x nl
    # ============================================================
    movq 64(%rsp), %r10   # E
    movq 72(%rsp), %r11   # F
    movq 88(%rsp), %r12   # G
    
    # rdi = i (outer loop, 0..ni-1)
    xorq %rdi, %rdi
    
.L_G_outer_i:
    cmpq 0(%rsp), %rdi    # i < ni?
    jge .L_G_done
    
    # rsi = j (middle loop, 0..nl-1)
    xorq %rsi, %rsi
    
.L_G_middle_j:
    cmpq 24(%rsp), %rsi   # j < nl?
    jge .L_G_next_i
    
    # Check if we can process 4 j's at once
    leaq 4(%rsi), %rax
    cmpq 24(%rsp), %rax   # j+4 <= nl?
    ja .L_G_scalar_j
    
    # Vectorized path
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator
    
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
    
    # Load F(k,j..j+3)
    movq %rcx, %rax
    imulq 24(%rsp), %rax  # k*nl
    addq %rsi, %rax
    leaq (%r11,%rax,8), %rax
    vmovupd (%rax), %ymm2
    
    vfmadd231pd %ymm2, %ymm1, %ymm0   # ymm0 += ymm2 * ymm1
    
    incq %rcx
    jmp .L_G_vector_k
    
.L_G_vector_done:
    # Store to G(i,j..j+3)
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
