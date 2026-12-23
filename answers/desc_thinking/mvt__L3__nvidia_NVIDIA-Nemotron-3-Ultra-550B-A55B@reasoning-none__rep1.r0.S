.section .text
.global mvt
.type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# RDI = n, RSI = x1, RDX = x2, RCX = y_1, R8 = y_2, R9 = A

mvt:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbp       # n
    movq %rsi, %r12       # x1
    movq %rdx, %r13       # x2
    movq %rcx, %r14       # y_1
    movq %r8,  %r15       # y_2
    movq %r9,  %rbx       # A

    testq %rbp, %rbp
    jle .Ldone

    # Main loop over rows i = 0 .. n-1
    xorl %eax, %eax       # i = 0
    .align 16
.Louter_loop:
    # --- Load A[i*n] (start of row i) ---
    movq %rax, %rcx
    imulq %rbp, %rcx      # rcx = i * n
    leaq (%rbx,%rcx,8), %rcx  # rcx = &A[i*n]

    # --- Load y_1[i], y_2[i] ---
    vmovsd (%r14,%rax,8), %xmm10   # y_1[i]
    vmovsd (%r15,%rax,8), %xmm11   # y_2[i]

    # --- Accumulators ---
    vxorpd %xmm12, %xmm12, %xmm12  # acc1 = 0
    vxorpd %xmm13, %xmm13, %xmm13  # acc2 = 0

    # --- Inner loop: j = 0 .. n-1, step 4 ---
    xorl %edx, %edx       # j = 0
    .align 16
.Linner_loop:
    # Load A[i*n + j .. j+3] (row elements)
    vmovupd (%rcx,%rdx,8), %ymm0   # A[i][j..j+3]
    # Load y_1[j..j+3]
    vmovupd (%r14,%rdx,8), %ymm1   # y_1[j..j+3]
    # Load y_2[j..j+3]
    vmovupd (%r15,%rdx,8), %ymm2   # y_2[j..j+3]

    # Broadcast y_1[i], y_2[i]
    vbroadcastsd %xmm10, %ymm3
    vbroadcastsd %xmm11, %ymm4

    # acc1 += A[i][j..j+3] * y_1[j..j+3]
    vfmadd231pd %ymm1, %ymm0, %ymm12
    # acc2 += A[i][j..j+3] * y_2[j..j+3]
    vfmadd231pd %ymm2, %ymm0, %ymm13

    addq $4, %rdx
    cmpq %rbp, %rdx
    jl .Linner_loop

    # --- Horizontal reduction of acc1 (ymm12) and acc2 (ymm13) ---
    # Reduce ymm12 -> xmm12
    vextractf128 $1, %ymm12, %xmm0
    vaddpd %xmm0, %xmm12, %xmm12
    vhaddpd %xmm12, %xmm12, %xmm12

    # Reduce ymm13 -> xmm13
    vextractf128 $1, %ymm13, %xmm1
    vaddpd %xmm1, %xmm13, %xmm13
    vhaddpd %xmm13, %xmm13, %xmm13

    # --- Update x1[i] and x2[i] ---
    vaddsd (%r12,%rax,8), %xmm12, %xmm12
    vmovsd %xmm12, (%r12,%rax,8)

    vaddsd (%r13,%rax,8), %xmm13, %xmm13
    vmovsd %xmm13, (%r13,%rax,8)

    incq %rax
    cmpq %rbp, %rax
    jl .Louter_loop

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mvt, .-mvt
