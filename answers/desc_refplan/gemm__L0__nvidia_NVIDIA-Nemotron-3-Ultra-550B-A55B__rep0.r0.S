.text
.global gemm
.type gemm, @function
gemm:
    pushq %rbx
    vzeroupper

    # rbx = nj & -4 (end of vector part over columns)
    movq %rsi, %rbx
    andq $-4, %rbx

    # Broadcast beta to ymm5 for vector scaling
    vbroadcastsd %xmm1, %ymm5

    # Registers:
    # rdi = ni (row counter)
    # rsi = nj (columns)
    # rdx = nk (inner dimension)
    # rcx = C (current row pointer)
    # r8  = A (current row pointer)
    # r9  = B (base pointer)
    # r10 = current row of B
    # r11 = k index
    # rax = column index j
    # xmm0 = alpha (preserved for scalar)
    # xmm1 = beta  (preserved for scalar)
    # ymm2 = broadcast(alpha * A[i][k])
    # ymm3, ymm4 = temporaries

.row_loop:
    testq %rdi, %rdi
    jz .done

    # --- Scale row of C by beta ---
    xorq %rax, %rax
    testq %rbx, %rbx
    jz .scalar_scale

.vector_scale_loop:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq $4, %rax
    cmpq %rbx, %rax
    jl .vector_scale_loop

.scalar_scale:
    cmpq %rsi, %rax
    jge .scale_done
.scalar_scale_loop:
    movsd (%rcx,%rax,8), %xmm3
    mulsd %xmm1, %xmm3
    movsd %xmm3, (%rcx,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl .scalar_scale_loop
.scale_done:

    # --- Initialize k loop ---
    xorq %r11, %r11          # k = 0
    movq %r9, %r10           # r10 = B (row 0)

.k_loop:
    cmpq %rdx, %r11
    jge .k_loop_done

    # s = alpha * A[i][k]
    movsd (%r8,%r11,8), %xmm2
    mulsd %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # --- Vector part over j ---
    xorq %rax, %rax
    testq %rbx, %rbx
    jz .scalar_k_loop

.vector_k_loop:
    vmovupd (%r10,%rax,8), %ymm3    # B[k][j..j+3]
    vmovupd (%rcx,%rax,8), %ymm4    # C[i][j..j+3]
    vmulpd %ymm2, %ymm3, %ymm3      # ymm3 = s * B
    vaddpd %ymm3, %ymm4, %ymm4      # ymm4 = C + s*B
    vmovupd %ymm4, (%rcx,%rax,8)    # store C
    addq $4, %rax
    cmpq %rbx, %rax
    jl .vector_k_loop

.scalar_k_loop:
    cmpq %rsi, %rax
    jge .k_loop_next
.scalar_k_loop_body:
    movsd (%r10,%rax,8), %xmm3      # B[k][j]
    mulsd %xmm2, %xmm3              # xmm3 = s * B[k][j]
    movsd (%rcx,%rax,8), %xmm4      # C[i][j]
    addsd %xmm3, %xmm4              # C[i][j] += s*B[k][j]
    movsd %xmm4, (%rcx,%rax,8)      # store C
    incq %rax
    cmpq %rsi, %rax
    jl .scalar_k_loop_body

.k_loop_next:
    leaq (%r10,%rsi,8), %r10        # advance B row pointer by 8*nj
    incq %r11
    jmp .k_loop

.k_loop_done:

    # Advance to next row of C and A
    leaq (%rcx,%rsi,8), %rcx        # C += 8*nj
    leaq (%r8,%rdx,8), %r8          # A += 8*nk
    decq %rdi
    jnz .row_loop

.done:
    vzeroupper
    popq %rbx
    ret

.size gemm, .-gemm
