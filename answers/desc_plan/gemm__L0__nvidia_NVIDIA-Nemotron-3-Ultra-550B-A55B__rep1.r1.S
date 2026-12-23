.section .text
.global gemm
.type gemm, @function

gemm:
    # Prologue: save callee-saved registers (6 registers = 48 bytes, keeps 16-byte alignment)
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Register assignment:
    # RDI = ni (outer loop counter, decrementing)
    # R12 = nj (constant)
    # R13 = nk (constant)
    # R14 = nj * 8 (row stride in bytes for C and B)
    # R15 = nk * 8 (row stride in bytes for A)
    # R10 = current C row pointer
    # R11 = current A row pointer
    # RBP = B base pointer (constant)
    # RBX = current B row pointer (updated each k)
    # YMM0 = broadcasted alpha (4 doubles)
    # YMM1 = broadcasted beta  (4 doubles)

    movq %rsi, %r12            # R12 = nj
    movq %rdx, %r13            # R13 = nk
    movq %rsi, %r14
    shlq $3, %r14              # R14 = nj * 8
    movq %rdx, %r15
    shlq $3, %r15              # R15 = nk * 8
    movq %rcx, %r10            # R10 = C_row_ptr (initially C base)
    movq %r8, %r11             # R11 = A_row_ptr (initially A base)
    movq %r9, %rbp             # RBP = B base (constant)

    vbroadcastsd %xmm0, %ymm0  # YMM0 = alpha (broadcast to 4 lanes)
    vbroadcastsd %xmm1, %ymm1  # YMM1 = beta  (broadcast to 4 lanes)

    # Outer loop over i (0 .. ni-1)
    testq %rdi, %rdi
    jle .Lend_i                # ni >= 1 by spec, but guard anyway

.Louter_i:
    # ---------------------------------------------------------
    # Scale current C row by beta: C[i*nj : i*nj+nj] *= beta
    # ---------------------------------------------------------
    movq %r12, %rcx            # RCX = nj
    movq %r10, %rsi            # RSI = pointer to C element (start of row)
    shrq $2, %rcx              # RCX = nj / 4 (number of vectors)
    jz .Lscalar_beta           # if nj < 4, skip vector loop

.Lvec_beta:
    vmovupd (%rsi), %ymm4      # load 4 doubles from C
    vmulpd %ymm1, %ymm4, %ymm4 # multiply by beta (YMM1 has beta in all lanes)
    vmovupd %ymm4, (%rsi)      # store back
    addq $32, %rsi             # advance by 32 bytes (4 doubles)
    decq %rcx
    jnz .Lvec_beta

.Lscalar_beta:
    movq %r12, %rcx
    andq $3, %rcx              # RCX = nj % 4
    jz .Lbeta_done             # no remainder

.Lscalar_beta_loop:
    vmovsd (%rsi), %xmm4       # load scalar C
    vmulsd %xmm1, %xmm4, %xmm4 # multiply by beta (low lane of XMM1)
    vmovsd %xmm4, (%rsi)       # store scalar C
    addq $8, %rsi
    decq %rcx
    jnz .Lscalar_beta_loop

.Lbeta_done:
    # ---------------------------------------------------------
    # Inner loop over k (0 .. nk-1)
    # ---------------------------------------------------------
    movq %r13, %rdx            # RDX = nk (k loop counter)
    movq %rbp, %rbx            # RBX = B_row_ptr = B base
    movq %r11, %rax            # RAX = A_element_ptr = A_row_ptr

.Louter_k:
    # Load A[i*nk + k] and compute alpha * A_ik in YMM2 (broadcast)
    vbroadcastsd (%rax), %ymm2  # broadcast A_ik to 4 lanes
    vmulpd %ymm0, %ymm2, %ymm2  # YMM2 = alpha * A_ik

    # Vector loop over j (step 4)
    movq %r12, %rcx            # RCX = nj
    movq %r10, %rsi            # RSI = C_row_ptr
    movq %rbx, %r8             # R8  = B_row_ptr (use R8 to avoid clobbering RDI)
    shrq $2, %rcx              # RCX = nj / 4
    jz .Lscalar_k

.Lvec_k:
    vmovupd (%r8), %ymm3       # load B vector (4 doubles)
    vmovupd (%rsi), %ymm4      # load C vector (4 doubles)
    vfmadd231pd %ymm2, %ymm3, %ymm4  # C = C + (alpha*A_ik) * B
    vmovupd %ymm4, (%rsi)      # store C vector
    addq $32, %r8              # advance B pointer
    addq $32, %rsi             # advance C pointer
    decq %rcx
    jnz .Lvec_k

.Lscalar_k:
    movq %r12, %rcx
    andq $3, %rcx              # RCX = nj % 4
    jz .Lk_done                # no remainder

.Lscalar_k_loop:
    vmovsd (%r8), %xmm3        # load B scalar
    vmovsd (%rsi), %xmm4       # load C scalar
    vfmadd231sd %xmm2, %xmm3, %xmm4  # C = C + (alpha*A_ik) * B (low lane)
    vmovsd %xmm4, (%rsi)       # store C scalar
    addq $8, %r8
    addq $8, %rsi
    decq %rcx
    jnz .Lscalar_k_loop

.Lk_done:
    # Advance pointers for next k
    addq $8, %rax              # A_element_ptr += 8
    addq %r14, %rbx            # B_row_ptr += nj*8
    decq %rdx
    jnz .Louter_k

    # ---------------------------------------------------------
    # End of i iteration: advance row pointers
    # ---------------------------------------------------------
    addq %r14, %r10            # C_row_ptr += nj*8
    addq %r15, %r11            # A_row_ptr += nk*8
    decq %rdi
    jnz .Louter_i

.Lend_i:
    # Epilogue: restore callee-saved registers
    vzeroupper                 # avoid AVX-SSE transition penalties
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size gemm, .-gemm
