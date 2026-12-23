.section .text
.global syrk
.type syrk, @function
syrk:
    # System V AMD64 ABI calling convention:
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx          # rbx = n
    movq    %rsi, %r15          # r15 = m
    movq    %rdx, %r12          # r12 = C (base)
    movq    %rcx, %r13          # r13 = A (base)

    vmovsd  %xmm0, %xmm10       # xmm10 = alpha
    vmovsd  %xmm1, %xmm11       # xmm11 = beta
    vbroadcastsd %xmm10, %ymm10 # ymm10 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm11, %ymm11 # ymm11 = [beta,  beta,  beta,  beta]

    xorq    %r14, %r14          # r14 = i = 0

.loop_i:
    cmpq    %rbx, %r14
    jge     .end_i

    # --- Scale lower triangle of row i by beta: C[i*n + j] *= beta for j=0..i ---
    movq    %r14, %rax
    imulq   %rbx, %rax              # rax = i * n
    leaq    (%r12,%rax,8), %r8      # r8 = &C[i*n]

    xorq    %rax, %rax              # rax = j = 0
.scale_loop:
    cmpq    %r14, %rax
    jg      .scale_done
    vmulsd  (%r8,%rax,8), %xmm11, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    jmp     .scale_loop
.scale_done:

    # --- Compute rank-1 update for row i ---
    xorq    %r8, %r8                # r8 = k = 0

.loop_k:
    cmpq    %r15, %r8
    jge     .end_k

    # Load A[i,k] and broadcast to ymm0
    movq    %r14, %rax
    imulq   %r15, %rax              # rax = i * m
    addq    %r8, %rax               # rax = i*m + k
    vmovsd  (%r13,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0       # ymm0 = A[i,k]
    vmulpd  %ymm10, %ymm0, %ymm0    # ymm0 = alpha * A[i,k]

    # Vectorized inner loop over j (step 4)
    movq    %r14, %rax
    imulq   %rbx, %rax              # rax = i * n
    leaq    (%r12,%rax,8), %r9      # r9 = &C[i*n]

    xorq    %r10, %r10              # r10 = j = 0
.loop_j_vec:
    leaq    4(%r10), %r11
    cmpq    %r14, %r11
    jg      .loop_j_scalar_entry

    vmovupd (%r9,%r10,8), %ymm1     # load C[i, j..j+3]
    # Load A[j..j+3, k]
    movq    %r10, %rax
    imulq   %r15, %rax              # rax = j * m
    addq    %r8, %rax               # rax = j*m + k
    vmovupd (%r13,%rax,8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1 # ymm1 += ymm0 * ymm2
    vmovupd %ymm1, (%r9,%r10,8)     # store C[i, j..j+3]

    addq    $4, %r10
    jmp     .loop_j_vec

.loop_j_scalar_entry:
    cmpq    %r14, %r10
    jg      .end_j

.loop_j_scalar:
    vmovsd  (%r9,%r10,8), %xmm1
    movq    %r10, %rax
    imulq   %r15, %rax              # rax = j * m
    addq    %r8, %rax               # rax = j*m + k
    vmovsd  (%r13,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9,%r10,8)
    incq    %r10
    cmpq    %r14, %r10
    jle     .loop_j_scalar

.end_j:
    incq    %r8
    jmp     .loop_k

.end_k:
    incq    %r14
    jmp     .loop_i

.end_i:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
