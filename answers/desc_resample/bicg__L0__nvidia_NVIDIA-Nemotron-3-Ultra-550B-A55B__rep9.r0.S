.text
.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) from stack before pushing callee-saved registers
    movq    8(%rsp), %r10          # r10 = r (base pointer)

    # Save callee-saved registers we will use
    pushq   %r12
    pushq   %r13

    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # Compute row stride in bytes: m * 8
    movq    %rdi, %r12
    shlq    $3, %r12               # r12 = row_stride = m * 8

    # Compute m/4 for vector loop count
    movq    %rdi, %r13
    shrq    $2, %r13               # r13 = m/4 (number of 4-element chunks)

    # Initialize current row pointer
    movq    %rdx, %r11             # r11 = current_row_ptr = A

    # Zero s array (length m)
    vxorpd  %ymm0, %ymm0, %ymm0    # ymm0 = 0
    xorq    %rax, %rax             # rax = element index (in doubles)

.Lzero_vec_loop:
    cmpq    %r13, %rax
    jge     .Lzero_remainder
    vmovupd %ymm0, (%rcx,%rax,8)   # store 4 zeros to s
    addq    $4, %rax
    jmp     .Lzero_vec_loop

.Lzero_remainder:
    # rax = m/4, compute start index for remainder = 4*(m/4)
    movq    %r13, %rdx
    shlq    $2, %rdx               # rdx = 4*(m/4)
    movq    %rdi, %rax             # rax = m (limit)
.Lzero_scalar_loop:
    cmpq    %rax, %rdx
    jge     .Lzero_done
    vmovsd  %xmm0, (%rcx,%rdx,8)   # store scalar zero
    incq    %rdx
    jmp     .Lzero_scalar_loop

.Lzero_done:
    # Outer loop over rows (i = 0 to n-1), rsi = n (counter)
    testq   %rsi, %rsi
    jz      .Louter_done

.Louter_loop:
    # Broadcast r[i] to ymm0
    vbroadcastsd (%r10), %ymm0     # ymm0 = r[i] in all 4 lanes

    # Zero q accumulator (ymm4)
    vxorpd  %ymm4, %ymm4, %ymm4

    # Inner vector loop over j (chunks of 4)
    xorq    %rax, %rax             # rax = chunk index (0 .. m/4-1)

.Linner_vec_loop:
    cmpq    %r13, %rax
    jge     .Linner_remainder

    # Load p[j*4 .. j*4+3]
    vmovupd (%r9,%rax,8), %ymm1
    # Load A[i*m + j*4 ..]
    vmovupd (%r11,%rax,8), %ymm2
    # Load s[j*4 ..]
    vmovupd (%rcx,%rax,8), %ymm3

    # q_acc += A * p
    vmulpd  %ymm1, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    # s += r[i] * A
    vmulpd  %ymm0, %ymm2, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)

    addq    $4, %rax
    jmp     .Linner_vec_loop

.Linner_remainder:
    # Scalar remainder loop for j from 4*(m/4) to m-1
    # Initialize scalar q accumulator
    vxorpd  %xmm5, %xmm5, %xmm5

    # Compute element index = rax * 4 (rax = m/4)
    movq    %rax, %rdx
    shlq    $2, %rdx               # rdx = element index

.Linner_scalar_loop:
    cmpq    %rdi, %rdx
    jge     .Linner_done

    # Load p[j], A[i*m+j], s[j]
    vmovsd  (%r9,%rdx,8), %xmm1
    vmovsd  (%r11,%rdx,8), %xmm2
    vmovsd  (%rcx,%rdx,8), %xmm3

    # q_acc_scalar += A * p
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm5, %xmm5

    # s += r[i] * A
    vmulsd  %xmm0, %xmm2, %xmm2    # xmm0 = low 64 bits of ymm0 = r[i]
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rdx,8)

    incq    %rdx
    jmp     .Linner_scalar_loop

.Linner_done:
    # Horizontal sum of ymm4 (4 partial sums) into xmm4
    vextractf128 $1, %ymm4, %xmm6
    vaddpd  %xmm6, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4    # xmm4[0] = sum of 4 elements

    # Add scalar remainder
    vaddsd  %xmm5, %xmm4, %xmm4

    # Store q[i]
    vmovsd  %xmm4, (%r8)

    # Advance pointers for next row
    addq    %r12, %r11             # current_row_ptr += row_stride
    addq    $8, %r10               # current_r_ptr += 8
    addq    $8, %r8                # current_q_ptr += 8

    decq    %rsi
    jnz     .Louter_loop

.Louter_done:
    # Restore callee-saved registers
    popq    %r13
    popq    %r12
    ret
