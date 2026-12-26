.section .text
.global gemm
.type gemm, @function
gemm:
    # ------------------------------------------------------------
    # System V AMD64 calling convention:
    #   rdi = ni,  rsi = nj,  rdx = nk
    #   xmm0 = alpha, xmm1 = beta
    #   r8 = C, r9 = A
    #   [rsp+8] = B   (6th argument on stack)
    # ------------------------------------------------------------

    # Save callee‑saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        # ni
    movq    %rsi, %r14        # nj
    movq    %rdx, %r13        # nk
    movq    %r8,  %r12        # C
    movq    %r9,  %r11        # A
    movq    56(%rsp), %r10    # B  (6th arg at rsp+8, but 6 pushes = 48 bytes, so 56(%rsp))

    # Broadcast alpha and beta to full YMM registers
    vmovsd  %xmm0, %xmm8
    vmovsd  %xmm1, %xmm9
    vbroadcastsd %xmm8, %ymm8     # ymm8  = alpha
    vbroadcastsd %xmm9, %ymm9     # ymm9  = beta

    xorq    %rax, %rax            # i = 0

.L_i_loop:
    cmpq    %r15, %rax
    jge     .L_i_done

    # --------------------------------------------------------
    # Scale C[i,:] by beta
    # --------------------------------------------------------
    movq    %rax, %rbp
    imulq   %r14, %rbp            # i * nj
    leaq    (%r12,%rbp,8), %rdi   # &C[i*nj]

    xorq    %rcx, %rcx            # j = 0
.L_scale_vec:
    leaq    4(%rcx), %rdx
    cmpq    %r14, %rdx
    ja      .L_scale_scalar
    vmovupd (%rdi,%rcx,8), %ymm0
    vmulpd  %ymm9, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq    $4, %rcx
    jmp     .L_scale_vec
.L_scale_scalar:
    cmpq    %r14, %rcx
    jge     .L_scale_done
    vmovsd  (%rdi,%rcx,8), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .L_scale_scalar
.L_scale_done:

    # --------------------------------------------------------
    # Accumulate A[i,k] * B[k,:] for k = 0 .. nk-1
    # --------------------------------------------------------
    xorq    %rbx, %rbx            # k = 0
.L_k_loop:
    cmpq    %r13, %rbx
    jge     .L_k_done

    # Load A[i*nk + k]  (scalar broadcast to ymm)
    movq    %rax, %rdx
    imulq   %r13, %rdx            # i * nk
    addq    %rbx, %rdx            # i*nk + k
    vmovsd  (%r11,%rdx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0     # ymm0 = A[i,k]

    # Multiply B[k,:] by A[i,k] and add to C[i,:]
    # B[k,:] starts at B + k*nj
    leaq    (%r10,%rbx,8), %rsi
    imulq   %r14, %rsi            # k * nj  (bytes: *8 later)
    leaq    (%r10,%rsi,8), %rsi   # &B[k*nj]

    xorq    %rcx, %rcx            # j = 0
.L_j_vec:
    leaq    4(%rcx), %rdx
    cmpq    %r14, %rdx
    ja      .L_j_scalar
    vmovupd (%rsi,%rcx,8), %ymm1      # load B[k, j:j+4]
    vfmadd231pd %ymm0, %ymm1, (%rdi,%rcx,8)  # C[i,j:j+4] += A[i,k]*B[k,j:j+4]
    addq    $4, %rcx
    jmp     .L_j_vec
.L_j_scalar:
    cmpq    %r14, %rcx
    jge     .L_j_done
    vmovsd  (%rsi,%rcx,8), %xmm1
    vfmadd231sd %xmm0, %xmm1, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .L_j_scalar
.L_j_done:

    incq    %rbx
    jmp     .L_k_loop
.L_k_done:

    incq    %rax
    jmp     .L_i_loop
.L_i_done:

    # Restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    vzeroupper
    ret

.size gemm, .-gemm
