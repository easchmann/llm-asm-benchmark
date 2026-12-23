.globl atax
.type  atax, @function

atax:
    // arguments:
    // rdi = m, rsi = n
    // rdx = A (m*n row-major)
    // rcx = x (n)
    // r8  = y (n)
    // r9  = tmp (m)

    pushq rbx
    pushq r12
    pushq r13
    pushq r14
    pushq r15

    // rdi = m, rsi = n
    movq %rdi, %r10      // r10 = m
    movq %rsi, %r11      // r11 = n

    // ---------------------------------------------------------------
    // 1) tmp = A * x
    //    for i in [0,m): tmp[i] = sum_j A[i,j]*x[j]
    // ---------------------------------------------------------------

    movq %rdx, %rax      // A row pointer (running)
    movq %r9, %rbx       // tmp pointer (running)
    movq %r10, %r12      // outer counter = m

tmp_outer:
    testq %r12, %r12
    jz  tmp_done

    // accumulate one row
    movq %rcx, %r13      // x pointer (running)
    movq %rax, %r14      // A row start
    movq %r11, %r15      // n counter

    vzeroall

    // 4 doubles/iter AVX
    movq %r15, %rdi
    shrq $2, %rdi
    jz  tmp_scalar

tmp_vec:
    vmovupd (%rax), %ymm0
    vmovupd (%r13), %ymm1
    vmulpd %ymm0, %ymm1, %ymm2
    vaddpd %ymm2, %ymm14, %ymm14
    addq $32, %rax
    addq $32, %r13
    decq %rdi
    jnz tmp_vec

tmp_scalar:
    movq %r15, %rdi
    andq $3, %rdi
    jz  tmp_store

tmp_slp:
    vmovsd (%rax), %xmm0
    vmovsd (%r13), %xmm0
    vmulsd %xmm0, %xmm0, %xmm3
    vaddsd %xmm3, %xmm15, %xmm15
    addq $8, %rax
    addq $8, %r13
    decq %rdi
    jnz tmp_slp

tmp_store:
    vextractf128 $1, %ymm14, %xmm2
    vaddpd %xmm2, %xmm15, %xmm15
    vaddpd  %xmm15, %xmm15, %xmm15
    vmovsd %xmm15, (%rbx)

    addq $8, %rbx
    // advance A row pointer by n*8
    movq %r11, %rdi
    shlq $3, %rdi
    addq %rdi, %r14
    movq %r14, %rax

    decq %r12
    jmp tmp_outer

tmp_done:

    // ---------------------------------------------------------------
    // 2) y = Aᵀ * tmp
    //    for i in [0,m):
    //       t = tmp[i]
    //       for j in [0,n): y[j] += A[i,j]*t
    // ---------------------------------------------------------------

    // zero y
    movq %r8, %rax
    movq %r11, %rdi      // n
    vpxor %xmm0, %xmm0, %xmm0
zero_loop:
    vmovupd %xmm0, (%rax)
    addq $16, %rax
    subq $2, %rdi
    jg  zero_loop

    // outer loop over rows i
    movq %rdx, %rax      // A row pointer (running)
    movq %r9, %r12       // tmp pointer (running)
    movq %r10, %r13      // m counter

y_outer:
    testq %r13, %r13
    jz  y_done

    // rax = &A[i,0], r12 = &tmp[i]
    vmovsd (%r12), %xmm15
    vbroadcastsd %xmm15, %ymm15

    movq %rax, %r14      // A row start
    xorq %rcx, %rcx      // j = 0

y_vec:
    movq %r11, %rdi
    subq %rcx, %rdi
    cmpq $4, %rdi
    jl  y_scalar

    vmovupd (%rax), %ymm0
    vmovupd (%r8, %rcx, 8), %ymm1
    vmulpd %ymm0, %ymm15, %ymm0
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r8, %rcx, 8)

    addq $32, %rax
    addq $4, %rcx
    jmp y_vec

y_scalar:
    cmpq %rcx, %r11
    jge y_next_check
    jmp y_next

y_next_check:
    cmpq %r11, %rcx
    jge y_next

y_slp:
    vmovsd (%rax), %xmm0
    vmovsd (%r8, %rcx, 8), %xmm2
    vmulsd %xmm0, %xmm15, %xmm0
    vaddsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%r8, %rcx, 8)
    addq $8, %rax
    incq %rcx
    cmpq %rcx, %r11
    jg  y_slp

y_next:
    incq %r12
    addq $8, %r12

    // advance A row pointer by n*8
    movq %r11, %rdi
    shlq $3, %rdi
    addq %rdi, %r14
    movq %r14, %rax

    decq %r13
    jmp y_outer

y_done:

    popq r15
    popq r14
    popq r13
    popq r12
    popq rbx
    ret
.size atax, .-atax
