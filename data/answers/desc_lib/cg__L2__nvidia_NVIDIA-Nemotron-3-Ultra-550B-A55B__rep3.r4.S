.section .rodata
.align 32
LC6:    .double 6.0
LC1:    .double 1.0
LCm1:   .double -1.0

.section .text
.globl cg
.type cg, @function

// Vector copy: dst = src (length in rbx)
.macro VEC_COPY dst, src, n_reg
    movq \src, %rsi
    movq \dst, %rdi
    movq \n_reg, %rbx
    movq %rbx, %rax
    andq $~3, %rax            // vector limit
    xorq %rcx, %rcx
1:  cmpq %rax, %rcx
    jge 2f
    vmovupd (%rsi,%rcx,8), %ymm0
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq $4, %rcx
    jmp 1b
2:  cmpq %rbx, %rcx
    jge 3f
    movsd (%rsi,%rcx,8), %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    jmp 2b
3:
.endm

// AXPY: y = alpha*x + y  (alpha in xmm0, x in rsi, y in rdi, n in rbx)
.macro VEC_AXPY alpha_reg, x, y, n_reg
    movq \x, %rsi
    movq \y, %rdi
    movq \n_reg, %rbx
    vbroadcastsd \alpha_reg, %ymm1
    movq %rbx, %rax
    andq $~3, %rax
    xorq %rcx, %rcx
1:  cmpq %rax, %rcx
    jge 2f
    vmovupd (%rsi,%rcx,8), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd (%rdi,%rcx,8), %ymm2
    vaddpd %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rcx,8)
    addq $4, %rcx
    jmp 1b
2:  cmpq %rbx, %rcx
    jge 3f
    movsd (%rsi,%rcx,8), %xmm0
    mulsd %xmm1, %xmm0
    movsd (%rdi,%rcx,8), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%rdi,%rcx,8)
    incq %rcx
    jmp 2b
3:
.endm

// SCAL: x = alpha*x  (alpha in xmm0, x in rdi, n in rbx)
.macro VEC_SCAL alpha_reg, x, n_reg
    movq \x, %rdi
    movq \n_reg, %rbx
    vbroadcastsd \alpha_reg, %ymm1
    movq %rbx, %rax
    andq $~3, %rax
    xorq %rcx, %rcx
1:  cmpq %rax, %rcx
    jge 2f
    vmovupd (%rdi,%rcx,8), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq $4, %rcx
    jmp 1b
2:  cmpq %rbx, %rcx
    jge 3f
    movsd (%rdi,%rcx,8), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    jmp 2b
3:
.endm

// DOT: xmm0 = x^T y  (x in rsi, y in rdi, n in rbx)
.macro VEC_DOT x, y, n_reg
    movq \x, %rsi
    movq \y, %rdi
    movq \n_reg, %rbx
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rbx, %rax
    andq $~3, %rax
    xorq %rcx, %rcx
1:  cmpq %rax, %rcx
    jge 2f
    vmovupd (%rsi,%rcx,8), %ymm1
    vmovupd (%rdi,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rcx
    jmp 1b
2:  vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    cmpq %rbx, %rcx
    jge 3f
4:  movsd (%rsi,%rcx,8), %xmm1
    movsd (%rdi,%rcx,8), %xmm2
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    incq %rcx
    cmpq %rbx, %rcx
    jl 4b
3:
.endm

// Vectorized matrix-vector product: dst = A*src (7-point Laplacian, zero Dirichlet)
// Uses r12=nx, r13=ny, r14=nz. Clobbers rax,rcx,rdx,rsi,rdi,r8,r9,r10,r11,ymm0-ymm7.
// Saves/restores r8,r9,r10,r11.
.macro MATVEC_VECTOR src, dst
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11

    movq \src, %r10          // src
    movq \dst, %r11          // dst

    // stride_i_bytes = ny * nz * 8
    movq %r13, %rax
    imulq %r14, %rax
    shlq $3, %rax
    movq %rax, %r8           // r8 = stride_i_bytes

    // stride_j_bytes = nz * 8
    movq %r14, %rax
    shlq $3, %rax
    movq %rax, %r9           // r9 = stride_j_bytes

    // Broadcast 6.0
    vbroadcastsd LC6(%rip), %ymm7

    xorq %rax, %rax          // i = 0
.Lmatvec_i\@:
    // i_stride_bytes = i * stride_i_bytes
    movq %rax, %rdx
    imulq %r8, %rdx          // rdx = i_stride_bytes

    xorq %rcx, %rcx          // j = 0
    // byte_base_src = src + i_stride_bytes
    leaq (%r10,%rdx), %rsi
    // byte_base_dst = dst + i_stride_bytes
    leaq (%r11,%rdx), %rdi

.Lmatvec_j\@:
    xorq %rdx, %rdx          // k = 0
.Lmatvec_k_vec\@:
    // Check if we have at least 4 elements left
    leaq 4(%rdx), %r10
    cmpq %r14, %r10
    jg .Lmatvec_k_scalar\@

    // Load center
    vmovupd (%rsi,%rdx,8), %ymm0
    vmulpd %ymm7, %ymm0, %ymm0   // val = 6 * u

    // i-1 neighbor
    testq %rax, %rax
    jz 1f
    movq %rsi, %r10
    subq %r8, %r10
    vmovupd (%r10,%rdx,8), %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
1:
    // i+1 neighbor
    movq %r12, %r10
    decq %r10
    cmpq %rax, %r10
    jle 2f
    movq %rsi, %r10
    addq %r8, %r10
    vmovupd (%r10,%rdx,8), %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
2:
    // j-1 neighbor
    testq %rcx, %rcx
    jz 3f
    movq %rsi, %r10
    subq %r9, %r10
    vmovupd (%r10,%rdx,8), %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
3:
    // j+1 neighbor
    movq %r13, %r10
    decq %r10
    cmpq %rcx, %r10
    jle 4f
    movq %rsi, %r10
    addq %r9, %r10
    vmovupd (%r10,%rdx,8), %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
4:
    // k-1 neighbor
    testq %rdx, %rdx
    jz 5f
    leaq -8(%rsi), %r10
    vmovupd (%r10,%rdx,8), %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
5:
    // k+1 neighbor
    leaq 4(%rdx), %r10
    cmpq %r14, %r10
    jge 6f
    leaq 8(%rsi), %r10
    vmovupd (%r10,%rdx,8), %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
6:

    // Store result
    vmovupd %ymm0, (%rdi,%rdx,8)

    addq $4, %rdx
    jmp .Lmatvec_k_vec\@

.Lmatvec_k_scalar\@:
    cmpq %r14, %rdx
    jge .Lmatvec_k_done\@
.Lmatvec_k_scalar_loop\@:
    // Compute base pointers for this j-row
    // center base = %rsi + %rdx*8
    // i-1 base = center base - %r8
    // i+1 base = center base + %r8
    // j-1 base = center base - %r9
    // j+1 base = center base + %r9
    // k-1 = center base - 8
    // k+1 = center base + 8

    movsd (%rsi,%rdx,8), %xmm0
    mulsd LC6(%rip), %xmm0

    // i-1
    testq %rax, %rax
    jz 1f
    movsd -8(%rsi,%r8,1), %xmm1   // WRONG: need (%rsi - %r8 + %rdx*8)
    // Correct: address = %rsi + %rdx*8 - %r8
    leaq (%rsi,%rdx,8), %r10
    subq %r8, %r10
    movsd (%r10), %xmm1
    subsd %xmm1, %xmm0
1:
    // i+1
    movq %r12, %r10
    decq %r10
    cmpq %rax, %r10
    jle 2f
    leaq (%rsi,%rdx,8), %r10
    addq %r8, %r10
    movsd (%r10), %xmm1
    subsd %xmm1, %xmm0
2:
    // j-1
    testq %rcx, %rcx
    jz 3f
    leaq (%rsi,%rdx,8), %r10
    subq %r9, %r10
    movsd (%r10), %xmm1
    subsd %xmm1, %xmm0
3:
    // j+1
    movq %r13, %r10
    decq %r10
    cmpq %rcx, %r10
    jle 4f
    leaq (%rsi,%rdx,8), %r10
    addq %r9, %r10
    movsd (%r10), %xmm1
    subsd %xmm1, %xmm0
4:
    // k-1
    testq %rdx, %rdx
    jz 5f
    leaq (%rsi,%rdx,8), %r10
    subq $8, %r10
    movsd (%r10), %xmm1
    subsd %xmm1, %xmm0
5:
    // k+1
    movq %r14, %r10
    decq %r10
    cmpq %rdx, %r10
    jle 6f
    leaq (%rsi,%rdx,8), %r10
    addq $8, %r10
    movsd (%r10), %xmm1
    subsd %xmm1, %xmm0
6:
    movsd %xmm0, (%rdi,%rdx,8)
    incq %rdx
    cmpq %r14, %rdx
    jl .Lmatvec_k_scalar_loop\@

.Lmatvec_k_done\@:
    incq %rcx
    cmpq %r13, %rcx
    jl .Lmatvec_j\@
    incq %rax
    cmpq %r12, %rax
    jl .Lmatvec_i\@

    popq %r11
    popq %r10
    popq %r9
    popq %r8
.endm

cg:
    // Load 7th argument (work) from stack before setting up frame
    movq 8(%rsp), %r10        // work

    // Standard prologue, save non-volatile registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Save arguments in callee-saved registers
    movq %rdi, %r12           // nx
    movq %rsi, %r13           // ny
    movq %rdx, %r14           // nz
    movq %rcx, %r15           // iters
    // r8 = b, r9 = x, r10 = work

    // Compute N = nx * ny * nz
    movq %r12, %rax
    imulq %r13, %rax
    imulq %r14, %rax
    movq %rax, %rbx           // N

    // Set up work pointers: r = work, p = work + N, Ap = work + 2*N
    // We keep r in %r10 (work base)
    // p and Ap will be computed on the fly

    // 1. Initial residual r = b - A*x
    // Compute Ap = A*x into temporary (work + 2*N)
    leaq (%r10,%rbx,8), %rax          // p = work + N
    leaq (%rax,%rbx,8), %rcx          // Ap = work + 2*N
    MATVEC_VECTOR %r9, %rcx           // Ap = A*x
    VEC_COPY %r10, %r8, %rbx          // r = b
    movsd LCm1(%rip), %xmm0           // -1.0
    VEC_AXPY %xmm0, %rcx, %r10, %rbx  // r = r - Ap

    // 2. p = r
    leaq (%r10,%rbx,8), %rax          // p = work + N
    VEC_COPY %rax, %r10, %rbx         // p = r

    // 3. rsold = r^T r
    VEC_DOT %r10, %r10, %rbx
    movsd %xmm0, %xmm2                // rsold in xmm2

    // 4. CG iterations
    testq %r15, %r15
    jz .Lreturn

.Lcg_loop:
    // a. Ap = A * p
    leaq (%r10,%rbx,8), %rax          // p
    leaq (%rax,%rbx,8), %rcx          // Ap
    MATVEC_VECTOR %rax, %rcx

    // b. pAp = p^T Ap
    VEC_DOT %rax, %rcx, %rbx          // xmm0 = pAp

    // c. alpha = rsold / pAp
    movsd %xmm2, %xmm3
    divsd %xmm0, %xmm3                // xmm3 = alpha

    // d. x = x + alpha * p
    VEC_AXPY %xmm3, %rax, %r9, %rbx

    // e. r = r - alpha * Ap
    movsd %xmm3, %xmm0
    mulsd LCm1(%rip), %xmm0           // -alpha
    VEC_AXPY %xmm0, %rcx, %r10, %rbx

    // f. rsnew = r^T r
    VEC_DOT %r10, %r10, %rbx          // xmm0 = rsnew

    // g. beta = rsnew / rsold
    movsd %xmm0, %xmm4
    divsd %xmm2, %xmm4                // xmm4 = beta

    // h. p = r + beta * p
    VEC_SCAL %xmm4, %rax, %rbx        // p = beta * p
    movsd LC1(%rip), %xmm0
    VEC_AXPY %xmm0, %r10, %rax, %rbx  // p = p + r

    // i. rsold = rsnew
    movsd %xmm0, %xmm2

    decq %r15
    jnz .Lcg_loop

.Lreturn:
    // Return rsold in xmm0
    movsd %xmm2, %xmm0

    // Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size cg, .-cg
