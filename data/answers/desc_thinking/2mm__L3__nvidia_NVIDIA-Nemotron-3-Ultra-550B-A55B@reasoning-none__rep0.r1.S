.section .text
.global mm2
.type mm2, @function

mm2:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # Stack: [rbp+16] = tmp, [rbp+24] = A, [rbp+32] = B, [rbp+40] = C, [rbp+48] = D
    movq %rdi, %r12       # ni
    movq %rsi, %r13       # nj
    movq %rdx, %r14       # nk
    movq %rcx, %r15       # nl
    movq 16(%rbp), %r8    # tmp
    movq 24(%rbp), %r9    # A
    movq 32(%rbp), %r10   # B
    movq 40(%rbp), %r11   # C
    movq 48(%rbp), %rbp   # D (reuse rbp, old rbp saved on stack)
    
    # Convert scalars to vectors
    vmovsd %xmm0, %xmm8   # alpha
    vmovsd %xmm1, %xmm9   # beta
    vbroadcastsd %xmm8, %ymm8   # ymm8 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm9, %ymm9   # ymm9 = [beta, beta, beta, beta]

    # --- Step 1: Compute tmp = alpha * A * B ---
    # tmp is ni x nj, A is ni x nk, B is nk x nj
    # Loop order: i (ni) -> k (nk) -> j (nj) vectorized
    xorq %rax, %rax       # i = 0
.loop_i_tmp:
    cmpq %r12, %rax
    jge .end_i_tmp
    
    xorq %rcx, %rcx       # k = 0
    movq %r8, %rdi        # tmp base for this i
    leaq (%rdi,%rax,8), %rdi  # tmp + i*nj (will add j later)
    movq %r9, %rsi        # A base for this i
    leaq (%rsi,%rax,8), %rsi  # A + i*nk (will add k later)
.loop_k_tmp:
    cmpq %r14, %rcx
    jge .end_k_tmp
    
    # Load A[i][k] and broadcast
    vmovsd (%rsi,%rcx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    
    # Multiply by alpha
    vmulpd %ymm8, %ymm0, %ymm0
    
    # Vectorized j loop
    xorq %rdx, %rdx       # j = 0
    movq %r10, %rbx       # B base for this k
    leaq (%rbx,%rcx,8), %rbx  # B + k*nj
.loop_j_tmp_vec:
    leaq 32(%rdx), %rsi
    cmpq %r13, %rsi
    jg .loop_j_tmp_scalar
    
    # Load B[k][j:j+3]
    vmovupd (%rbx,%rdx,8), %ymm1
    # FMA: tmp[i][j:j+3] += alpha * A[i][k] * B[k][j:j+3]
    vfmadd231pd %ymm0, %ymm1, (%rdi,%rdx,8)
    
    addq $4, %rdx
    jmp .loop_j_tmp_vec

.loop_j_tmp_scalar:
    cmpq %r13, %rdx
    jge .end_j_tmp
    vmovsd (%rbx,%rdx,8), %xmm1
    vfmadd231sd %xmm0, %xmm1, (%rdi,%rdx,8)
    incq %rdx
    jmp .loop_j_tmp_scalar

.end_j_tmp:
    incq %rcx
    jmp .loop_k_tmp

.end_k_tmp:
    incq %rax
    jmp .loop_i_tmp

.end_i_tmp:

    # --- Step 2: Update D = beta * D + tmp * C ---
    # D is ni x nl, tmp is ni x nj, C is nj x nl
    # Loop order: i (ni) -> k (nj) -> j (nl) vectorized
    xorq %rax, %rax       # i = 0
.loop_i_D:
    cmpq %r12, %rax
    jge .end_i_D
    
    # Scale D[i][:] by beta
    xorq %rdx, %rdx       # j = 0
    movq %rbp, %rdi       # D base for this i
    leaq (%rdi,%rax,8), %rdi  # D + i*nl
.loop_D_scale_vec:
    leaq 32(%rdx), %rsi
    cmpq %r15, %rsi
    jg .loop_D_scale_scalar
    vmulpd %ymm9, (%rdi,%rdx,8), %ymm0
    vmovupd %ymm0, (%rdi,%rdx,8)
    addq $4, %rdx
    jmp .loop_D_scale_vec

.loop_D_scale_scalar:
    cmpq %r15, %rdx
    jge .end_D_scale
    vmulsd %xmm9, (%rdi,%rdx,8), %xmm0
    vmovsd %xmm0, (%rdi,%rdx,8)
    incq %rdx
    jmp .loop_D_scale_scalar

.end_D_scale:
    
    # Accumulate tmp * C
    xorq %rcx, %rcx       # k = 0
    movq %r8, %rsi        # tmp base for this i
    leaq (%rsi,%rax,8), %rsi  # tmp + i*nj
.loop_k_D:
    cmpq %r13, %rcx
    jge .end_k_D
    
    # Load tmp[i][k] and broadcast
    vmovsd (%rsi,%rcx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    
    # Vectorized j loop (over nl)
    xorq %rdx, %rdx       # j = 0
    movq %r11, %rbx       # C base for this k
    leaq (%rbx,%rcx,8), %rbx  # C + k*nl
.loop_j_D_vec:
    leaq 32(%rdx), %rsi
    cmpq %r15, %rsi
    jg .loop_j_D_scalar
    
    # Load C[k][j:j+3]
    vmovupd (%rbx,%rdx,8), %ymm1
    # FMA: D[i][j:j+3] += tmp[i][k] * C[k][j:j+3]
    vfmadd231pd %ymm0, %ymm1, (%rdi,%rdx,8)
    
    addq $4, %rdx
    jmp .loop_j_D_vec

.loop_j_D_scalar:
    cmpq %r15, %rdx
    jge .end_j_D
    vmovsd (%rbx,%rdx,8), %xmm1
    vfmadd231sd %xmm0, %xmm1, (%rdi,%rdx,8)
    incq %rdx
    jmp .loop_j_D_scalar

.end_j_D:
    incq %rcx
    jmp .loop_k_D

.end_k_D:
    incq %rax
    jmp .loop_i_D

.end_i_D:

    # Epilogue
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
