.globl atax
.type atax, @function

atax:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8  = y
    # r9  = tmp

    movq %rdi, %r13          # r13 = m
    movq %rsi, %r12          # r12 = n
    movq %r8, %r15           # r15 = y pointer (preserve)

    # ---- Zero y[0..n-1] ----
    xorl %ebx, %ebx          # j = 0
    cmpq $8, %r12
    jl  .Lzero_y_scalar

    # Vector zero (8 doubles at a time)
    vpxor %ymm0, %ymm0, %ymm0
    movq %r12, %rax
    andq $-8, %rax           # vector count
    xorl %ebx, %ebx
.Lzero_y_vec:
    vmovupd %ymm0, (%r15,%rbx,8)
    addq $8, %rbx
    cmpq %rax, %rbx
    jl  .Lzero_y_vec

.Lzero_y_scalar:
    cmpq %r12, %rbx
    jge .Lzero_done
.Lzero_y_loop:
    movq $0, %rax
    movq %rax, (%r15,%rbx,8)   # store double 0.0 (64-bit zero)
    incq %rbx
    cmpq %r12, %rbx
    jl  .Lzero_y_loop
.Lzero_done:

    # ---- Main outer loop over i ----
    xorl %ebp, %ebp          # i = 0
.Louter_loop:
    cmpq %r13, %rbp
    jge .Ldone

    # tmp[i] = 0.0
    movq $0, %rax
    movq %rax, (%r9,%rbp,8)

    # Pointer to row i of A
    movq %rdx, %r14
    movq %rbp, %rbx          # i
    imulq %r12, %rbx         # i*n
    shlq $3, %rbx            # *8 bytes
    addq %rbx, %r14
    xorl %ebx, %ebx          # j = 0

    # ---- Compute tmp[i] = sum_j A[i*n+j]*x[j] ----
    cmpq $8, %r12
    jl  .Ltmp_scalar

    movq %r12, %rax
    andq $-8, %rax           # vector count
    vxorpd %ymm0, %ymm0, %ymm0
.Ltmp_vec:
    vmovupd (%r14,%rbx,8), %ymm1
    vmovupd (%rcx,%rbx,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $8, %rbx
    cmpq %rax, %rbx
    jl  .Ltmp_vec

    # Horizontal sum of ymm0 -> tmp[i]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%rbp,8)

.Ltmp_scalar:
    cmpq %r12, %rbx
    jge .Ltmp_done
.Ltmp_scalar_loop:
    movsd (%r14,%rbx,8), %xmm0
    mulsd (%rcx,%rbx,8), %xmm0
    addsd (%r9,%rbp,8), %xmm0
    movsd %xmm0, (%r9,%rbp,8)
    incq %rbx
    cmpq %r12, %rbx
    jl  .Ltmp_scalar_loop
.Ltmp_done:

    # ---- Update y[j] += A[i*n+j]*tmp[i] ----
    movsd (%r9,%rbp,8), %xmm0   # tmp[i]
    vbroadcastsd %xmm0, %ymm1   # broadcast

    xorl %ebx, %ebx          # j = 0
    cmpq $8, %r12
    jl  .Ly_scalar

    movq %r12, %rax
    andq $-8, %rax
.Ly_vec:
    vmovupd (%r14,%rbx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%r15,%rbx,8), %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r15,%rbx,8)
    addq $8, %rbx
    cmpq %rax, %rbx
    jl  .Ly_vec

.Ly_scalar:
    cmpq %r12, %rbx
    jge .Ly_done
.Ly_scalar_loop:
    movsd (%r14,%rbx,8), %xmm2
    mulsd (%r9,%rbp,8), %xmm2
    addsd (%r15,%rbx,8), %xmm2
    movsd %xmm2, (%r15,%rbx,8)
    incq %rbx
    cmpq %r12, %rbx
    jl  .Ly_scalar_loop
.Ly_done:

    incq %rbp                # i++
    jmp .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size atax, .-atax
