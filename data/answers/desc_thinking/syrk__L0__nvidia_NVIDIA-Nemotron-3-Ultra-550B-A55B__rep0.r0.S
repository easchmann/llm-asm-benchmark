.section .text
.globl syrk
.type syrk, @function
syrk:
    # Prologue: save callee-saved registers
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, r8 = C, r9 = A
    movq    %rdi, %r10            # r10 = n
    movq    %rsi, %r11            # r11 = m

    # Broadcast alpha and beta to two lanes of XMM registers
    vmovddup %xmm0, %xmm2         # xmm2 = [alpha, alpha]
    vmovddup %xmm1, %xmm3         # xmm3 = [beta, beta]

    # Precompute stride_A = m * 8
    leaq    (%r11,%r11,8), %r12   # r12 = m*8 (since 9*8=72? Wait: lea (r11,r11,8) = r11 + 8*r11 = 9*r11. That's wrong.)
    # Correct: stride_A = m * 8. Use leaq (%r11,%r11,3), %r12? No, 8 = 2^3. Use leaq (,%r11,8), %r12.
    leaq    (,%r11,8), %r12       # r12 = m * 8

    # Initialize loop counters
    xorq    %rax, %rax            # i = 0
    xorq    %rdi, %rdi            # i_n = i * n = 0
    xorq    %rsi, %rsi            # i_m = i * m = 0

.Louter_i:
    cmpq    %r10, %rax
    jge     .Lend_outer_i

    # Compute C_row_ptr = C + i_n * 8
    leaq    (%r8,%rdi,8), %r13    # r13 = C_row_ptr

    # Scale lower triangle row i by beta
    movq    %r13, %rdx            # rdx = current C pointer
    movq    %rax, %rcx
    incq    %rcx
    shrq    $1, %rcx              # rcx = (i+1)/2 (number of vector pairs)
    testq   %rcx, %rcx
    jz      .Lscale_remainder

.Lscale_vec:
    vmovupd (%rdx), %xmm4
    vmulpd  %xmm3, %xmm4, %xmm4
    vmovupd %xmm4, (%rdx)
    addq    $16, %rdx
    decq    %rcx
    jnz     .Lscale_vec

.Lscale_remainder:
    testq   $1, %rax              # if i is even, there is a remainder element at j=i
    jnz     .Lafter_scale
    vmovsd  (%rdx), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx)

.Lafter_scale:
    # Inner loop over k
    xorq    %r15, %r15            # k = 0

.Lk_loop:
    cmpq    %r11, %r15
    jge     .Lend_k_loop

    # Load a_ik = A[i*m + k]
    leaq    (%r9,%rsi,8), %rdx    # rdx = A_i_row_ptr
    vmovsd  (%rdx,%r15,8), %xmm4  # load a_ik
    vunpcklpd %xmm4, %xmm4, %xmm4 # duplicate to both lanes
    vmulpd  %xmm2, %xmm4, %xmm4   # xmm4 = alpha * a_ik (two copies)

    # A_col_base = A + k*8
    leaq    (%r9,%r15,8), %rdx
    movq    %rdx, %r14            # r14 = j_ptr_A (starts at A[0,k])
    movq    %r13, %rdx            # rdx = C_ptr (starts at C_row_ptr)

    # Vector loop over j (same count as scaling)
    movq    %rax, %rcx
    incq    %rcx
    shrq    $1, %rcx              # rcx = (i+1)/2
    testq   %rcx, %rcx
    jz      .Lj_remainder

.Lj_vec_loop:
    # Load A[j,k] and A[j+1,k] into xmm5
    vmovlpd (%r14), %xmm5
    vmovhpd %r12(%r14), %xmm5     # r12 = stride_A = m*8
    vmulpd  %xmm4, %xmm5, %xmm5   # multiply by alpha*a_ik

    # Load C[i,j] and C[i,j+1], add, store
    vmovupd (%rdx), %xmm0
    vaddpd  %xmm5, %xmm0, %xmm0
    vmovupd %xmm0, (%rdx)

    # Increment pointers: j += 2
    addq    %r12, %r14
    addq    %r12, %r14            # r14 += 2 * stride_A
    addq    $16, %rdx             # rdx += 16 (two doubles)
    decq    %rcx
    jnz     .Lj_vec_loop

.Lj_remainder:
    testq   $1, %rax              # if i is even, process j=i
    jnz     .Lend_j_loop
    vmovsd  (%r14), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vmovsd  (%rdx), %xmm0
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)

.Lend_j_loop:
    incq    %r15
    jmp     .Lk_loop

.Lend_k_loop:
    # Update i_n and i_m for next i
    addq    %r10, %rdi            # i_n += n
    addq    %r11, %rsi            # i_m += m
    incq    %rax
    jmp     .Louter_i

.Lend_outer_i:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size syrk, .-syrk
