.section .rodata
.align 8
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

// Matrix-vector product: dst = A*src (7-point Laplacian, zero Dirichlet)
// Uses: r12=nx, r13=ny, r14=nz, rbx=N. Clobbers rax,rcx,rdx,r8,r9,r10,r11,rbp,rsi,rdi.
// Saves/restores caller's rbp,rsi,rdi,r8,r9,r10.
.macro MATVEC_CALL src, dst
    pushq %rbp
    pushq %rsi
    pushq %rdi
    pushq %r8
    pushq %r9
    pushq %r10
    movq \src, %rsi
    movq \dst, %rdi
    movq %r14, %r8            // stride_j = nz
    movq %r13, %rax
    imulq %r14, %rax          // stride_i = ny * nz
    movq %rax, %r8            // r8 = stride_i
    xorq %rbp, %rbp           // i = 0
.Lmatvec_i_\@:
    xorq %r9, %r9             // j = 0
    movq %rbp, %rax
    imulq %r8, %rax           // rax = i * stride_i
.Lmatvec_j_\@:
    movq %r9, %rcx
    imulq %r14, %rcx          // rcx = j * nz
    addq %rax, %rcx           // rcx = base = i*stride_i + j*nz
    xorq %r11, %r11           // k = 0
.Lmatvec_k_\@:
    movsd (%rsi,%rcx,8), %xmm0
    mulsd LC6(%rip), %xmm0
    testq %r11, %r11
    jz 1f
    movsd -8(%rsi,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
1:
    movq %r14, %rax
    decq %rax
    cmpq %r11, %rax
    jle 2f
    movsd 8(%rsi,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
2:
    testq %r9, %r9
    jz 3f
    movq %rcx, %rax
    subq %r14, %rax
    addq %r11, %rax
    movsd (%rsi,%rax,8), %xmm1
    subsd %xmm1, %xmm0
3:
    movq %r13, %rax
    decq %rax
    cmpq %r9, %rax
    jle 4f
    movq %rcx, %rax
    addq %r14, %rax
    addq %r11, %rax
    movsd (%rsi,%rax,8), %xmm1
    subsd %xmm1, %xmm0
4:
    testq %rbp, %rbp
    jz 5f
    movq %rcx, %rax
    subq %r8, %rax
    addq %r11, %rax
    movsd (%rsi,%rax,8), %xmm1
    subsd %xmm1, %xmm0
5:
    movq %r12, %rax
    decq %rax
    cmpq %rbp, %rax
    jle 6f
    movq %rcx, %rax
    addq %r8, %rax
    addq %r11, %rax
    movsd (%rsi,%rax,8), %xmm1
    subsd %xmm1, %xmm0
6:
    movsd %xmm0, (%rdi,%rcx,8)
    incq %r11
    cmpq %r14, %r11
    jl .Lmatvec_k_\@
    incq %r9
    cmpq %r13, %r9
    jl .Lmatvec_j_\@
    incq %rbp
    cmpq %r12, %rbp
    jl .Lmatvec_i_\@
    popq %r10
    popq %r9
    popq %r8
    popq %rdi
    popq %rsi
    popq %rbp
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

    // Save arguments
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

    // Set up work pointers
    movq %r10, %rbp           // r = work
    leaq (%r10,%rbx,8), %rsi  // p = work + N*8
    leaq (%rsi,%rbx,8), %rdi  // Ap = p + N*8 = work + 2*N*8

    // 1. Initial residual r = b - A*x
    MATVEC_CALL %r9, %rdi     // Ap = A*x
    VEC_COPY %rbp, %r8, %rbx  // r = b
    movsd LCm1(%rip), %xmm0   // -1.0
    VEC_AXPY %xmm0, %rdi, %rbp, %rbx  // r = r - Ap

    // 2. p = r
    VEC_COPY %rsi, %rbp, %rbx

    // 3. rsold = r^T r
    VEC_DOT %rbp, %rbp, %rbx
    movsd %xmm0, %xmm2        // rsold in xmm2

    // 4. CG iterations
    testq %r15, %r15
    jz .Lreturn
    movq %r15, %rcx           // loop counter
.Lcg_loop:
    // a. Ap = A * p
    MATVEC_CALL %rsi, %rdi

    // b. pAp = p^T Ap
    VEC_DOT %rsi, %rdi, %rbx  // xmm0 = pAp

    // c. alpha = rsold / pAp
    movsd %xmm2, %xmm3
    divsd %xmm0, %xmm3        // xmm3 = alpha

    // d. x = x + alpha * p
    VEC_AXPY %xmm3, %rsi, %r9, %rbx

    // e. r = r - alpha * Ap
    movsd %xmm3, %xmm0
    mulsd LCm1(%rip), %xmm0   // -alpha
    VEC_AXPY %xmm0, %rdi, %rbp, %rbx

    // f. rsnew = r^T r
    VEC_DOT %rbp, %rbp, %rbx  // xmm0 = rsnew

    // g. beta = rsnew / rsold
    movsd %xmm0, %xmm4
    divsd %xmm2, %xmm4        // xmm4 = beta

    // h. p = r + beta * p
    VEC_SCAL %xmm4, %rsi, %rbx     // p = beta * p
    movsd LC1(%rip), %xmm0
    VEC_AXPY %xmm0, %rbp, %rsi, %rbx  // p = p + r

    // i. rsold = rsnew
    movsd %xmm0, %xmm2

    decq %rcx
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
