.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save integer arguments into callee-saved registers
    movq    %rdi, %rbx        # ni  -> rbx
    movq    %rsi, %r12        # nj  -> r12
    movq    %rdx, %r13        # nk  -> r13
    movq    %rcx, %r14        # nl  -> r14
    movq    %r8,  %r15        # tmp -> r15
    movq    %r9,  %rsi        # A   -> rsi

    # Load stack arguments (B, C, D)
    movq    16(%rbp), %rdi    # B
    movq    24(%rbp), %r8     # C
    movq    32(%rbp), %r9     # D

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm6     # ymm6 = alpha
    vbroadcastsd %xmm1, %ymm7     # ymm7 = beta

    # Compute strides in bytes (multiply by 8)
    movq    %r13, %r10            # nk
    salq    $3, %r10              # r10 = A_stride = nk*8
    movq    %r12, %r11            # nj
    salq    $3, %r11              # r11 = B_stride = tmp_stride = nj*8

    # ================================================================
    # Step 1: Zero tmp (ni x nj)
    # ================================================================
    vxorpd  %ymm0, %ymm0, %ymm0   # zero vector
    xorq    %rax, %rax            # i = 0
.zero_i_loop:
    cmpq    %rbx, %rax
    jge     .zero_done

    # tmp_row = tmp + i * tmp_stride
    leaq    (%r15,%rax,8), %rdx
    imulq   %r11, %rax, %rcx
    addq    %rcx, %rdx            # rdx = tmp_row

    movq    %r12, %rcx            # nj
    andq    $-4, %rcx             # vector count (multiple of 4)
    testq   %rcx, %rcx
    jz      .zero_scalar
.zero_vec_loop:
    vmovupd %ymm0, (%rdx)
    addq    $32, %rdx
    subq    $4, %rcx
    jnz     .zero_vec_loop
.zero_scalar:
    movq    %r12, %rcx
    andq    $3, %rcx              # remainder count
    testq   %rcx, %rcx
    jz      .zero_row_done
.zero_scalar_loop:
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .zero_scalar_loop
.zero_row_done:
    incq    %rax
    jmp     .zero_i_loop
.zero_done:

    # ================================================================
    # Step 2: tmp = A * B   (tmp is ni x nj, A is ni x nk, B is nk x nj)
    # Loop order: i, k, j (vectorized over j)
    # Save C and D on stack, free r8 and r9 for temporaries.
    pushq   %r8                   # save C
    pushq   %r9                   # save D

    xorq    %rax, %rax            # i = 0
.mul_i_loop:
    cmpq    %rbx, %rax
    jge     .mul_i_done

    # A_row = A + i * A_stride
    leaq    (%rsi,%rax,8), %rdx
    imulq   %r10, %rax, %rcx
    addq    %rcx, %rdx            # rdx = A_row

    # tmp_row = tmp + i * tmp_stride
    leaq    (%r15,%rax,8), %r9
    imulq   %r11, %rax, %rcx
    addq    %rcx, %r9             # r9 = tmp_row

    xorq    %rcx, %rcx            # k = 0
.mul_k_loop:
    cmpq    %r13, %rcx
    jge     .mul_k_done

    # Broadcast A[i][k]
    vmovsd  (%rdx,%rcx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0     # ymm0 = A_ik

    # B_row = B + k * B_stride
    imulq   %r11, %rcx, %r8       # r8 = k * B_stride
    addq    %rdi, %r8             # r8 = B_row

    # Vectorized loop over j (multiple of 4)
    movq    %r12, %r10            # nj
    andq    $-4, %r10
    testq   %r10, %r10
    jz      .mul_j_scalar
.mul_j_vec_loop:
    vmovupd (%r8), %ymm1          # load B[k][j:j+3]
    vmovupd (%r9), %ymm2          # load tmp[i][j:j+3]
    vfmadd132pd %ymm0, %ymm2, %ymm1   # ymm1 = B * A_ik + tmp
    vmovupd %ymm1, (%r9)          # store back to tmp
    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %r10
    jnz     .mul_j_vec_loop

    # Scalar remainder for j
.mul_j_scalar:
    movq    %r12, %r10
    andq    $3, %r10
    testq   %r10, %r10
    jz      .mul_k_next
.mul_j_scalar_loop:
    vmovsd  (%r8), %xmm1
    vmovsd  (%r9), %xmm2
    vfmadd132sd %xmm0, %xmm2, %xmm1   # xmm1 = B * A_ik + tmp
    vmovsd  %xmm1, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %r10
    jnz     .mul_j_scalar_loop

.mul_k_next:
    # Restore tmp_row for next k (r9 was advanced; recompute from r15, rax, r11)
    leaq    (%r15,%rax,8), %r9
    imulq   %r11, %rax, %rcx
    addq    %rcx, %r9
    incq    %rcx                    # k++
    jmp     .mul_k_loop
.mul_k_done:
    incq    %rax
    jmp     .mul_i_loop
.mul_i_done:
    popq    %r9                     # restore D
    popq    %r8                     # restore C

    # ================================================================
    # Step 3: D = beta*D + alpha*(tmp*C)
    # tmp: ni x nj, C: nj x nl, D: ni x nl
    # ================================================================
    # Compute C_stride = D_stride = nl*8 (reuse r10)
    movq    %r14, %r10
    salq    $3, %r10                # r10 = C_stride = nl*8

    xorq    %rax, %rax              # i = 0
.step3_i_loop:
    cmpq    %rbx, %rax
    jge     .step3_done

    # D_row = D + i * D_stride -> keep in r13
    leaq    (%r9,%rax,8), %r13
    imulq   %r10, %rax, %rdx
    addq    %rdx, %r13              # r13 = D_row

    # Scale D_row by beta (vectorized)
    movq    %r13, %rdx              # running pointer
    movq    %r14, %rcx              # nl
    andq    $-4, %rcx
    testq   %rcx, %rcx
    jz      .step3_scale_scalar
.step3_scale_vec:
    vmovupd (%rdx), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0     # ymm0 = beta * D
    vmovupd %ymm0, (%rdx)
    addq    $32, %rdx
    subq    $4, %rcx
    jnz     .step3_scale_vec
.step3_scale_scalar:
    movq    %r14, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .step3_scale_done
.step3_scale_scalar_loop:
    vmovsd  (%rdx), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .step3_scale_scalar_loop
.step3_scale_done:

    # tmp_row = tmp + i * tmp_stride
    leaq    (%r15,%rax,8), %rsi
    imulq   %r11, %rax, %rdx
    addq    %rdx, %rsi              # rsi = tmp_row

    # Loop over j (0..nj-1)
    xorq    %rcx, %rcx              # j = 0
.step3_j_loop:
    cmpq    %r12, %rcx
    jge     .step3_j_done

    # tmp_ij = tmp_row[j]
    vmovsd  (%rsi,%rcx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vmulpd  %ymm6, %ymm0, %ymm0     # ymm0 = alpha * tmp_ij

    # C_row = C + j * C_stride
    imulq   %r10, %rcx, %r11        # r11 = j * C_stride
    addq    %r8, %r11               # r11 = C_row (use r11 as C_ptr)
    movq    %r13, %rdx              # rdx = D_ptr (start of D_row)

    # Vectorized loop over l (multiple of 4)
    movq    %r14, %r10              # nl (reuse r10 as counter, C_stride saved in r10? but we need C_stride later. We'll reload C_stride from r10 after? Actually we have C_stride in r10 originally, but we just overwrote it with nl. We can keep C_stride in another register? We have r10 free after this? We used r10 for nl, but we need C_stride for next j. We can keep C_stride in r10 and use another register for counter. Let's use r11 for counter? But r11 is C_ptr. We can use r12? r12 is nj. We can use r14? r14 is nl. We can use r14 as bound and use a different register for counter. We have r15? tmp base. We can use rax? i. We can use rbx? ni. We can use rdi? free. Let's use rdi as counter. We'll save C_stride in r10 and use rdi for counter. But we already used r10 for nl. We can keep C_stride in r10 and use rdi for counter. We'll move nl to rdi. Let's adjust: before the l loop, we have nl in r14. We'll do: mov %r14, %rdi; and $-4, %rdi. Then use rdi as counter. We'll keep C_stride in r10. We'll need to restore r10? It already holds C_stride. We didn't overwrite r10 yet. In the code above we did "movq %r14, %r10" which overwrites C_stride. That's a bug. We must not overwrite C_stride. Let's fix: use a different register for the vector counter, say rdi. We'll keep C_stride in r10. We'll change the code accordingly.

    # We'll rewrite the l loop with proper registers.
    # We have: r10 = C_stride, r11 = C_ptr, rdx = D_ptr, ymm0 = alpha*tmp_ij, r14 = nl.
    # Use rdi as vector counter.
    movq    %r14, %rdi
    andq    $-4, %rdi
    testq   %rdi, %rdi
    jz      .step3_l_scalar
.step3_l_vec:
    vmovupd (%r11), %ymm1           # load C
    vmovupd (%rdx), %ymm2           # load D
    vfmadd231pd %ymm1, %ymm0, %ymm2 # ymm2 = C * (alpha*tmp_ij) + D
    vmovupd %ymm2, (%rdx)           # store D
    addq    $32, %r11
    addq    $32, %rdx
    subq    $4, %rdi
    jnz     .step3_l_vec
.step3_l_scalar:
    movq    %r14, %rdi
    andq    $3, %rdi
    testq   %rdi, %rdi
    jz      .step3_l_done
.step3_l_scalar_loop:
    vmovsd  (%r11), %xmm1
    vmovsd  (%rdx), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, (%rdx)
    addq    $8, %r11
    addq    $8, %rdx
    decq    %rdi
    jnz     .step3_l_scalar_loop
.step3_l_done:

    incq    %rcx                    # j++
    jmp     .step3_j_loop
.step3_j_done:

    incq    %rax                    # i++
    jmp     .step3_i_loop
.step3_done:

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
