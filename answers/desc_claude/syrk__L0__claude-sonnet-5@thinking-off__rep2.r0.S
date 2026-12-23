.text
.globl syrk
.type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A

syrk:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    movq    %rdi, %r8        # n
    movq    %rsi, %r9        # m
    movq    %rdx, %r10       # C
    movq    %rcx, %r11       # A

    # broadcast alpha and beta into xmm2/xmm3 (packed, for vector use)
    vmovsd  %xmm0, %xmm2, %xmm2
    vunpcklpd %xmm2, %xmm2, %xmm2   # xmm2 = alpha,alpha (low128)
    vmovsd  %xmm1, %xmm3, %xmm3
    vunpcklpd %xmm3, %xmm3, %xmm3   # xmm3 = beta,beta

    vbroadcastsd %xmm0, %ymm4   # ymm4 = alpha x4  (alpha still in xmm0)
    vbroadcastsd %xmm1, %ymm5   # ymm5 = beta x4

    xorq    %r12, %r12      # i = 0
.i_loop:
    cmpq    %r8, %r12
    jge     .done

    movq    %r12, %rax
    imulq   %r8, %rax
    leaq    (%r10, %rax, 8), %r13   # r13 = &C[i*n]   (row base)

    # number of elements to process: j in [0, i], count = i+1
    movq    %r12, %r14
    incq    %r14                 # r14 = i+1 (count)

    # ---- scale by beta: C[i*n + j] *= beta for j=0..i ----
    xorq    %r15, %r15           # j = 0
    movq    %r14, %rbp
    subq    $4, %rbp             # rbp = count - 4
.scale_vec:
    cmpq    %r15, %rbp
    jl      .scale_tail
    vmovupd (%r13, %r15, 8), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r13, %r15, 8)
    addq    $4, %r15
    cmpq    %r15, %rbp
    jge     .scale_vec
.scale_tail:
    cmpq    %r14, %r15
    jge     .scale_done
    vmovsd  (%r13, %r15, 8), %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6
    vmovsd  %xmm6, (%r13, %r15, 8)
    incq    %r15
    jmp     .scale_tail
.scale_done:

    # ---- k loop ----
    movq    %r12, %rax
    imulq   %r9, %rax
    leaq    (%r11, %rax, 8), %rbx   # rbx = &A[i*m]

    xorq    %rcx, %rcx           # k = 0
.k_loop:
    cmpq    %r9, %rcx
    jge     .i_next

    vmovsd  (%rbx, %rcx, 8), %xmm6   # A[i*m+k]
    vmulsd  %xmm0, %xmm6, %xmm6      # alpha * A[i*m+k]  -> scalar in xmm6
    vbroadcastsd %xmm6, %ymm7        # ymm7 = (alpha*A[i*m+k]) x4

    # j loop: C[i*n+j] += ymm7 * A[j*m+k]
    xorq    %r15, %r15
.j_vec:
    cmpq    %r15, %rbp
    jl      .j_tail
    # load A[j*m+k], A[(j+1)*m+k], A[(j+2)*m+k], A[(j+3)*m+k] -- strided, gather manually
    movq    %r15, %rdx
    imulq   %r9, %rdx
    addq    %rcx, %rdx
    leaq    (%r11, %rdx, 8), %rdx    # &A[j*m+k]

    vmovsd  (%rdx), %xmm8
    movq    %r9, %rax
    leaq    (%rdx, %rax, 8), %rdx
    vmovsd  (%rdx), %xmm9
    leaq    (%rdx, %rax, 8), %rdx
    vmovsd  (%rdx), %xmm10
    leaq    (%rdx, %rax, 8), %rdx
    vmovsd  (%rdx), %xmm11

    vunpcklpd %xmm9, %xmm8, %xmm8    # xmm8 = [A_j0, A_j1]
    vunpcklpd %xmm11, %xmm10, %xmm10 # xmm10 = [A_j2, A_j3]
    vinsertf128 $1, %xmm10, %ymm8, %ymm8  # ymm8 = [A_j0,A_j1,A_j2,A_j3]

    vmovupd (%r13, %r15, 8), %ymm6
    vfmadd231pd %ymm7, %ymm8, %ymm6
    vmovupd %ymm6, (%r13, %r15, 8)

    addq    $4, %r15
    cmpq    %r15, %rbp
    jge     .j_vec
.j_tail:
    cmpq    %r14, %r15
    jge     .k_next
    movq    %r15, %rdx
    imulq   %r9, %rdx
    addq    %rcx, %rdx
    vmovsd  (%r11, %rdx, 8), %xmm8
    vmulsd  %xmm6, %xmm8, %xmm8       # (alpha*A[i*m+k]) * A[j*m+k], using scalar xmm6
    vmovsd  (%r13, %r15, 8), %xmm9
    vaddsd  %xmm8, %xmm9, %xmm9
    vmovsd  %xmm9, (%r13, %r15, 8)
    incq    %r15
    jmp     .j_tail
.k_next:
    incq    %rcx
    jmp     .k_loop

.i_next:
    incq    %r12
    jmp     .i_loop

.done:
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size syrk, .-syrk
