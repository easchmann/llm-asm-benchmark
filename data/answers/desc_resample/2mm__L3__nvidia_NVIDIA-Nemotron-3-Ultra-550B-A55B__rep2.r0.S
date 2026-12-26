.section .text
.global mm2
.type mm2, @function
mm2:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save integer arguments
    movq    %rdi, %r12        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r14        # nk
    movq    %rcx, %r15        # nl

    # Load pointer arguments from stack (B, C, D)
    movq    48(%rsp), %r10    # B
    movq    56(%rsp), %r11    # C
    movq    64(%rsp), %rbx    # D

    # tmp in %r8, A in %r9

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm0     # ymm0 = alpha
    vbroadcastsd %xmm1, %ymm1     # ymm1 = beta

    # Zero tmp (ni * nj elements)
    movq    %r12, %rax
    imulq   %r13, %rax            # rax = ni * nj
    testq   %rax, %rax
    jz      .zero_done
    movq    %r8, %rdi             # tmp pointer
    xorq    %rcx, %rcx            # index
    vxorpd  %ymm2, %ymm2, %ymm2   # zero vector
.zero_loop:
    cmpq    %rax, %rcx
    jge     .zero_done
    leaq    4(%rcx), %rdx
    cmpq    %rax, %rdx
    jg      .zero_scalar
    vmovupd %ymm2, (%rdi,%rcx,8)
    addq    $4, %rcx
    jmp     .zero_loop
.zero_scalar:
    movq    $0, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .zero_loop
.zero_done:

    # First kernel: tmp = alpha * A * B
    # Loop i from 0 to ni-1
    xorq    %rax, %rax            # i
.loop_i:
    cmpq    %r12, %rax
    jge     .done_i
    # Loop k from 0 to nk-1
    xorq    %rcx, %rcx            # k
.loop_k:
    cmpq    %r14, %rcx
    jge     .done_k
    # Load a = A[i*nk + k]
    movq    %rax, %rdx
    imulq   %r14, %rdx            # i*nk
    addq    %rcx, %rdx            # i*nk + k
    vmovsd  (%r9,%rdx,8), %xmm2   # load a
    vbroadcastsd %xmm2, %ymm2     # broadcast a
    vmulpd  %ymm0, %ymm2, %ymm2   # ymm2 = a * alpha

    # Inner loop over j (0 to nj-1 step 4)
    xorq    %rdx, %rdx            # j
.loop_j:
    cmpq    %r13, %rdx
    jge     .done_j
    leaq    4(%rdx), %rsi
    cmpq    %r13, %rsi
    jg      .loop_j_scalar
    # Vectorized
    movq    %rcx, %rsi
    imulq   %r13, %rsi            # k*nj
    addq    %rdx, %rsi            # k*nj + j
    vmovupd (%r10,%rsi,8), %ymm3  # b
    movq    %rax, %rsi
    imulq   %r13, %rsi            # i*nj
    addq    %rdx, %rsi            # i*nj + j
    vmovupd (%r8,%rsi,8), %ymm4   # tmp_val
    vfmadd231pd %ymm3, %ymm2, %ymm4   # tmp_val += a_alpha * b
    vmovupd %ymm4, (%r8,%rsi,8)
    addq    $4, %rdx
    jmp     .loop_j
.loop_j_scalar:
    movq    %rcx, %rsi
    imulq   %r13, %rsi
    addq    %rdx, %rsi
    vmovsd  (%r10,%rsi,8), %xmm3  # b
    movq    %rax, %rsi
    imulq   %r13, %rsi
    addq    %rdx, %rsi
    vmovsd  (%r8,%rsi,8), %xmm4   # tmp_val
    vmulsd  %xmm2, %xmm3, %xmm3   # a_alpha * b
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rsi,8)
    incq    %rdx
    jmp     .loop_j
.done_j:
    incq    %rcx
    jmp     .loop_k
.done_k:
    incq    %rax
    jmp     .loop_i
.done_i:

    # Second kernel: D = beta * D + tmp * C
    # First scale D by beta
    movq    %r12, %rax
    imulq   %r15, %rax            # ni * nl
    testq   %rax, %rax
    jz      .scale_done
    movq    %rbx, %rdi            # D pointer
    xorq    %rcx, %rcx
.scale_loop:
    cmpq    %rax, %rcx
    jge     .scale_done
    leaq    4(%rcx), %rdx
    cmpq    %rax, %rdx
    jg      .scale_scalar
    vmovupd (%rdi,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2   # beta * D
    vmovupd %ymm2, (%rdi,%rcx,8)
    addq    $4, %rcx
    jmp     .scale_loop
.scale_scalar:
    vmovsd  (%rdi,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .scale_loop
.scale_done:

    # Accumulate tmp * C into D
    xorq    %rax, %rax            # i
.loop_i2:
    cmpq    %r12, %rax
    jge     .done_i2
    xorq    %rcx, %rcx            # j
.loop_j2:
    cmpq    %r13, %rcx
    jge     .done_j2
    # Load t = tmp[i*nj + j]
    movq    %rax, %rdx
    imulq   %r13, %rdx            # i*nj
    addq    %rcx, %rdx            # i*nj + j
    vmovsd  (%r8,%rdx,8), %xmm2   # t
    vbroadcastsd %xmm2, %ymm2     # broadcast t

    # Inner loop over l (0 to nl-1 step 4)
    xorq    %rdx, %rdx            # l
.loop_l:
    cmpq    %r15, %rdx
    jge     .done_l
    leaq    4(%rdx), %rsi
    cmpq    %r15, %rsi
    jg      .loop_l_scalar
    # Load c = C[j*nl + l]
    movq    %rcx, %rsi
    imulq   %r15, %rsi            # j*nl
    addq    %rdx, %rsi            # j*nl + l
    vmovupd (%r11,%rsi,8), %ymm3  # c
    # Load d = D[i*nl + l]
    movq    %rax, %rsi
    imulq   %r15, %rsi            # i*nl
    addq    %rdx, %rsi            # i*nl + l
    vmovupd (%rbx,%rsi,8), %ymm4  # d
    vfmadd231pd %ymm3, %ymm2, %ymm4   # d += t * c
    vmovupd %ymm4, (%rbx,%rsi,8)
    addq    $4, %rdx
    jmp     .loop_l
.loop_l_scalar:
    movq    %rcx, %rsi
    imulq   %r15, %rsi
    addq    %rdx, %rsi
    vmovsd  (%r11,%rsi,8), %xmm3  # c
    movq    %rax, %rsi
    imulq   %r15, %rsi
    addq    %rdx, %rsi
    vmovsd  (%rbx,%rsi,8), %xmm4  # d
    vmulsd  %xmm2, %xmm3, %xmm3   # t * c
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbx,%rsi,8)
    incq    %rdx
    jmp     .loop_l
.done_l:
    incq    %rcx
    jmp     .loop_j2
.done_j2:
    incq    %rax
    jmp     .loop_i2
.done_i2:

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size mm2, .-mm2
