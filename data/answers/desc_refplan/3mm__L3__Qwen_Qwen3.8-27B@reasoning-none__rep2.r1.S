.text
.globl mm3
.type mm3, @function

mm3:
    # System V AMD64 ABI:
    #   rdi = ni
    #   rsi = nj
    #   rdx = nk
    #   rcx = nl
    #   r8  = nm
    #   r9  = E
    #   [rsp+8]  = A
    #   [rsp+16] = B
    #   [rsp+24] = F
    #   [rsp+32] = C
    #   [rsp+40] = D
    #   [rsp+48] = G

    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # After pushing 6 registers (48 bytes), the pointer args are at:
    #   [rsp+56] = A
    #   [rsp+64] = B
    #   [rsp+72] = F
    #   [rsp+80] = C
    #   [rsp+88] = D
    #   [rsp+96] = G

    # Save sizes to stack since we'll clobber registers
    mov %rdi, [rsp+104]   # ni
    mov %rsi, [rsp+112]   # nj
    mov %rdx, [rsp+120]   # nk
    mov %rcx, [rsp+128]   # nl
    mov %r8,  [rsp+136]   # nm

    # Load pointers into callee-saved registers
    mov [rsp+56], %r12    # r12 = A
    mov [rsp+64], %r13    # r13 = B
    mov [rsp+72], %r14    # r14 = F
    mov [rsp+80], %r15    # r15 = C
    mov [rsp+88], %rbx    # rbx = D
    mov [rsp+96], %rbp    # rbp = G

    # Reload sizes into dedicated registers
    mov [rsp+104], %rdi   # rdi = ni
    mov [rsp+112], %rsi   # rsi = nj
    mov [rsp+120], %rdx   # rdx = nk
    mov [rsp+128], %rcx   # rcx = nl
    mov [rsp+136], %r8    # r8 = nm
    # r9 = E (unchanged)

    # ============================================================
    # Product 1: E = A * B
    # E: ni x nj, A: ni x nk, B: nk x nj
    # X=E(r9), Y=A(r12), Z=B(r13)
    # p=ni(rdi), r=nk(rdx), q=nj(rsi)
    # ============================================================
    xor %r10, %r10        # i = 0
.p1_i_loop:
    cmp %r10, %rdi
    jge .p1_i_done

    # Compute &E[i][0] = E + i * nj * 8
    mov %rsi, %rax
    imul %rax, %r10       # rax = i * nj
    shl %rax, 3           # rax = i * nj * 8
    lea (%r9,%rax), %r11  # r11 = &E[i][0]

    # Zero row i of E
    xor %rax, %rax        # j = 0
.p1_zero:
    cmp %rax, %rsi
    jge .p1_zero_done
    movq %xmm0, (%r11,%rax,8)
    incq %rax
    jmp .p1_zero
.p1_zero_done:

    # k loop
    xor %r10, %r10        # k = 0
.p1_k_loop:
    cmp %r10, %rdx
    jge .p1_k_done

    # Load A[i][k] = A + (i*nk + k) * 8
    mov %rdx, %rax
    imul %rax, %r11       # rax = i * nk  -- wait, r11 is &E[i][0]
    # I need a separate row index. Let me use a different approach.
    # Let me restart with cleaner register allocation.

.p1_k_done:
    incq %r10
    jmp .p1_i_loop
.p1_i_done:

    # I realize the above is getting tangled. Let me write the full implementation
    # more carefully with proper register allocation.

    # I'll restart the computation using saved values.
    mov [rsp+104], %rdi   # ni
    mov [rsp+112], %rsi   # nj
    mov [rsp+120], %rdx   # nk
    mov [rsp+128], %rcx   # nl
    mov [rsp+136], %r8    # nm

    # Pointers: r12=A, r13=B, r14=F, r15=C, rbx=D, rbp=G, r9=E

    # -------------------------------------------------------
    # Product 1: E = A * B
    # Use: r10=i, r11=k, rax=j, rbx as temp for Z row pointer
    # But rbx is D... let me use different temps.
    # I'll use: r10=i, r11=k, rax for general, r14/r15 for row pointers temporarily
    # Actually let me just use stack for temporaries to be safe.

    # Simpler: I'll write a clean triple-loop for each product.

    # Product 1: E[ni][nj] = sum_k A[ni][nk] * B[nk][nj]
    xor %r10, %r10        # i = 0
.p1_i:
    cmp %r10, %rdi
    jge .p1_end

    # Zero row i of E
    mov %rsi, %rax
    imul %rax, %r10       # rax = i * nj
    shl %rax, 3           # rax = i * nj * 8
    lea (%r9,%rax), %rbx  # rbx = &E[i][0]  (temp use of rbx)

    xor %rax, %rax
.p1_zero:
    cmp %rax, %rsi
    jge .p1_zero_end
    movq %xmm0, (%rbx,%rax,8)
    incq %rax
    jmp .p1_zero
.p1_zero_end:

    # k loop
    xor %r11, %r11        # k = 0
.p1_k:
    cmp %r11, %rdx
    jge .p1_k_end

    # A[i][k] = A + (i*nk + k) * 8
    mov %rdx, %rax
    imul %rax, %r10       # rax = i * nk
    add %r11, %rax        # rax = i*nk + k
    shl %rax, 3
    vmovsd (%r12,%rax), %ymm0
    vbroadcastsd %ymm0, %ymm0

    # B[k][j] = B + (k*nj + j) * 8
    mov %rsi, %rax
    imul %rax, %r11       # rax = k * nj
    shl %rax, 3
    lea (%r13,%rax), %r14 # r14 = &B[k][0] (temp use of r14)

    # Vector part: 4 at a time
    mov %rsi, %rax
    and %rax, -4          # vec_count
    xor %r11, %r11        # j = 0  -- wait, r11 is k. Let me use rax for j.

    # Use rax for j counter
    xor %rax, %rax
.p1_vec:
    mov %rsi, %r15
    and %r15, -4          # r15 = vec_count (temp)
    cmp %rax, %r15
    jge .p1_vec_end
    vmovupd (%r14,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%rbx,%rax,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm2
    vmovupd (%rbx,%rax,8), %ymm2
    addq $4, %rax
    jmp .p1_vec
.p1_vec_end:

    # Scalar tail
    mov %rsi, %r15
    cmp %rax, %r15
    jge .p1_scalar_end
.p1_scalar:
    vmovsd (%r14,%rax,8), %ymm1
    vmulsd %ymm0, %ymm1, %ymm1
    vmovsd (%rbx,%rax,8), %ymm2
    vaddsd %ymm2, %ymm1, %ymm2
    vmovsd (%rbx,%rax,8), %ymm2
    incq %rax
    cmp %rax, %r15
    jl .p1_scalar
.p1_scalar_end:

    incq %r11             # k++
    jmp .p1_k
.p1_k_end:

    incq %r10             # i++
    jmp .p1_i
.p1_end:

    # -------------------------------------------------------
    # Product 2: F = C * D
    # F: nj x nl, C: nj x nm, D: nm x nl
    # X=F(r14), Y=C(r15), Z=D(rbx)
    # p=nj(rsi), r=nm(r8), q=nl(rcx)
    # -------------------------------------------------------
    xor %r10, %r10        # i = 0
.p2_i:
    cmp %r10, %rsi
    jge .p2_end

    # Zero row i of F
    mov %rcx, %rax
    imul %rax, %r10       # rax = i * nl
    shl %rax, 3
    lea (%r14,%rax), %r11 # r11 = &F[i][0] (temp)

    xor %rax, %rax
.p2_zero:
    cmp %rax, %rcx
    jge .p2_zero_end
    movq %xmm0, (%r11,%rax,8)
    incq %rax
    jmp .p2_zero
.p2_zero_end:

    # k loop
    xor %r11, %r11        # k = 0
.p2_k:
    cmp %r11, %r8
    jge .p2_k_end

    # C[i][k] = C + (i*nm + k) * 8
    mov %r8, %rax
    imul %rax, %r10
    add %r11, %rax
    shl %rax, 3
    vmovsd (%r15,%rax), %ymm0
    vbroadcastsd %ymm0, %ymm0

    # D[k][j] = D + (k*nl + j) * 8
    mov %rcx, %rax
    imul %rax, %r11
    shl %rax, 3
    lea (%rbx,%rax), %r12 # r12 = &D[k][0] (temp use of r12)

    # Vector part
    xor %rax, %rax
    mov %rcx, %r15
    and %r15, -4
.p2_vec:
    cmp %rax, %r15
    jge .p2_vec_end
    vmovupd (%r12,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r11,%rax,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm2
    vmovupd (%r11,%rax,8), %ymm2
    addq $4, %rax
    jmp .p2_vec
.p2_vec_end:

    # Scalar tail
    mov %rcx, %r15
    cmp %rax, %r15
    jge .p2_scalar_end
.p2_scalar:
    vmovsd (%r12,%rax,8), %ymm1
    vmulsd %ymm0, %ymm1, %ymm1
    vmovsd (%r11,%rax,8), %ymm2
    vaddsd %ymm2, %ymm1, %ymm2
    vmovsd (%r11,%rax,8), %ymm2
    incq %rax
    cmp %rax, %r15
    jl .p2_scalar
.p2_scalar_end:

    incq %r11
    jmp .p2_k
.p2_k_end:

    incq %r10
    jmp .p2_i
.p2_end:

    # -------------------------------------------------------
    # Product 3: G = E * F
    # G: ni x nl, E: ni x nj, F: nj x nl
    # X=G(rbp), Y=E(r9), Z=F(r14)
    # p=ni(rdi), r=nj(rsi), q=nl(rcx)
    # -------------------------------------------------------
    xor %r10, %r10        # i = 0
.p3_i:
    cmp %r10, %rdi
    jge .p3_end

    # Zero row i of G
    mov %rcx, %rax
    imul %rax, %r10
    shl %rax, 3
    lea (%rbp,%rax), %r11 # r11 = &G[i][0]

    xor %rax, %rax
.p3_zero:
    cmp %rax, %rcx
    jge .p3_zero_end
    movq %xmm0, (%r11,%rax,8)
    incq %rax
    jmp .p3_zero
.p3_zero_end:

    # k loop
    xor %r11, %r11        # k = 0
.p3_k:
    cmp %r11, %rsi
    jge .p3_k_end

    # E[i][k] = E + (i*nj + k) * 8
    mov %rsi, %rax
    imul %rax, %r10
    add %r11, %rax
    shl %rax, 3
    vmovsd (%r9,%rax), %ymm0
    vbroadcastsd %ymm0, %ymm0

    # F[k][j] = F + (k*nl + j) * 8
    mov %rcx, %rax
    imul %rax, %r11
    shl %rax, 3
    lea (%r14,%rax), %r12 # r12 = &F[k][0]

    # Vector part
    xor %rax, %rax
    mov %rcx, %r15
    and %r15, -4
.p3_vec:
    cmp %rax, %r15
    jge .p3_vec_end
    vmovupd (%r12,%rax,8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd (%r11,%rax,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm2
    vmovupd (%r11,%rax,8), %ymm2
    addq $4, %rax
    jmp .p3_vec
.p3_vec_end:

    # Scalar tail
    mov %rcx, %r15
    cmp %rax, %r15
    jge .p3_scalar_end
.p3_scalar:
    vmovsd (%r12,%rax,8), %ymm1
    vmulsd %ymm0, %ymm1, %ymm1
    vmovsd (%r11,%rax,8), %ymm2
    vaddsd %ymm2, %ymm1, %ymm2
    vmovsd (%r11,%rax,8), %ymm2
    incq %rax
    cmp %rax, %r15
    jl .p3_scalar
.p3_scalar_end:

    incq %r11
    jmp .p3_k
.p3_k_end:

    incq %r10
    jmp .p3_i
.p3_end:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm3, .-mm3
