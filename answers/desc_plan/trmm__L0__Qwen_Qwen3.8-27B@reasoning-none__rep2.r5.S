    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Args: %rdi=m, %rsi=n, %xmm0=alpha, %rcx=A, %r8=B
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        # r15 = m
    movq    %rsi, %r12        # r12 = n
    movq    %rcx, %r13        # r13 = A base
    movq    %r8,  %r14        # r14 = B base

    # Store alpha on stack (we'll reload it when needed)
    movsd   %xmm0, 0(%rsp)

    # Precompute strides
    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, %rbx        # rbx = m*8 (stride for A column)

    movq    %r12, %rax
    shlq    $3, %rax
    movq    %rax, %r10        # r10 = n*8 (stride for B rows)

    # i = 0
    movq    $0, %r11          # r11 = i

.L_loop_i:
    # Compute B row i pointer: B + i * n*8
    movq    %r11, %rax
    imulq   %r10, %rax
    addq    %r14, %rax        # rax = &B[i][0]

    # Compute k loop count: m-1-i
    movq    %r15, %rcx
    decq    %rcx
    subq    %r11, %rcx        # rcx = m-1-i
    testq   %rcx, %rcx
    jle     .L_scale_i

    # Compute A column pointer for k=i+1: A + ((i+1)*m + i)*8
    movq    %r11, %r8
    incq    %r8
    imulq   %rbx, %r8         # (i+1)*m*8
    movq    %r11, %rdx
    shlq    $3, %rdx          # i*8
    addq    %r13, %rdx        # A + i*8
    addq    %r8, %rdx         # rdx = &A[i+1][i]

    # B_k_ptr for k=i+1: B + (i+1)*n*8
    movq    %rax, %r9
    addq    %r10, %r9         # r9 = &B[i+1][0]

    # k loop
.L_k_loop:
    # Load A[k][i] into xmm1
    movsd   (%rdx), %xmm1

    # j loop: process n elements
    movq    %r12, %rdi        # rdi = n
    movq    %rax, %rcx        # rcx = B_i + j
    movq    %r9, %r8          # r8 = B_k + j

    # Vector part: process 8 doubles at a time
.L_j_vec:
    cmpq    $8, %rdi
    jl      .L_j_scalar

    # Broadcast xmm1 to ymm2
    vmovsd  %xmm1, %xmm2
    vshufpd $1, %xmm2, %xmm2, %xmm2

    vmovupd (%rcx), %ymm0
    vmovupd (%r8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm0
    vmovupd %ymm0, (%rcx)

    addq    $64, %rcx
    addq    $64, %r8
    subq    $8, %rdi
    jmp     .L_j_vec

.L_j_scalar:
    testq   %rdi, %rdi
    jle     .L_after_j

.L_j_scalar_loop:
    movsd   (%r8), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   (%rcx), %xmm0
    addsd   %xmm3, %xmm0
    movsd   %xmm0, (%rcx)

    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdi
    testq   %rdi, %rdi
    jne     .L_j_scalar_loop

.L_after_j:
    # Advance for next k
    addq    %rbx, %rdx        # A_col += m*8
    addq    %r10, %r9         # B_k += n*8

    decq    %rcx
    testq   %rcx, %rcx
    jg      .L_k_loop

.L_scale_i:
    # Multiply B[i][0..n-1] by alpha
    movq    %r12, %rdi        # rdi = n
    movq    %rax, %rcx        # rcx = &B[i][0]

    # Load alpha and broadcast to ymm1
    movsd   0(%rsp), %xmm1
    vshufpd $1, %xmm1, %xmm1, %xmm1
    vmovdqu %xmm1, %xmm1      # This is wrong, let me fix

    # Actually, let me just use scalar multiply for simplicity in the scale step
    # Since we only need to multiply by alpha once per row, and alpha is a scalar
    # Let's just do it element by element with scalar SSE

.L_scale_loop:
    testq   %rdi, %rdi
    jle     .L_next_i

    movsd   (%rcx), %xmm0
    mulsd   0(%rsp), %xmm0
    movsd   %xmm0, (%rcx)

    addq    $8, %rcx
    decq    %rdi
    jmp     .L_scale_loop

.L_next_i:
    incq    %r11
    movq    %r15, %rcx
    cmpq    %rcx, %r11
    jl      .L_loop_i

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size trmm, .-trmm
