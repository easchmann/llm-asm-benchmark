.globl gemm
.text

gemm:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Save dimensions
    movq %rdi, %rbx        // ni
    movq %rsi, %rbp        // nj
    movq %rdx, %r12        // nk

    // Move pointers to callee-saved regs
    movq %rcx, %r13        // C
    movq %r8,  %r14        // A
    movq %r9,  %r15        // B

    // Save alpha and beta in xmm12, xmm13
    vmovapd %xmm0, %xmm12
    vmovapd %xmm1, %xmm13

    // Broadcast beta to ymm13 (for vector scaling)
    vbroadcastsd %xmm13, %ymm13

    // Outer loop over i
    xorq %r9, %r9          // i = 0
.Li_loop:
    cmpq %rbx, %r9
    jae .Ldone

    // C_row = C + i*nj
    movq %r13, %r10
    movq %rbp, %rax
    imulq %r9, %rax        // i * nj
    shlq $3, %rax
    addq %rax, %r10        // r10 = C_row

    // A_row = A + i*nk
    movq %r14, %r11
    movq %r12, %rax
    imulq %r9, %rax        // i * nk
    shlq $3, %rax
    addq %rax, %r11        // r11 = A_row

    // Step 1: C_row[j] *= beta
    movq %rbp, %rcx        // j counter
    xorq %rdx, %rdx
.Lbeta_vec:
    cmpq $4, %rcx
    jb .Lbeta_scalar_start
    // vector loop: 4 doubles
    vmovupd (%r10,%rdx,8), %ymm0
    vmulpd %ymm13, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rdx,8)
    subq $4, %rcx
    addq $4, %rdx
    jmp .Lbeta_vec

.Lbeta_scalar_start:
    xorq %rax, %rax
.Lbeta_scalar:
    cmpq %rcx, %rax
    jae .Lbeta_done
    movsd (%r10,%rdx,8), %xmm0
    mulsd %xmm13, %xmm0
    movsd %xmm0, (%r10,%rdx,8)
    incq %rdx
    incq %rax
    jmp .Lbeta_scalar

.Lbeta_done:

    // Step 2: for k in 0..nk-1
    xorq %r8, %r8          // k = 0
.Lk_loop:
    cmpq %r12, %r8
    jae .Lnext_i

    // A_val = A_row[k]
    movsd (%r11,%r8,8), %xmm0
    vmulsd %xmm12, %xmm0, %xmm0   // alpha * A_val
    vbroadcastsd %xmm0, %ymm14     // broadcast alpha*A_val

    // B_row = B + k*nj
    movq %r15, %rcx
    movq %rbp, %rax
    imulq %r8, %rax        // k * nj
    shlq $3, %rax
    addq %rax, %rcx        // rcx = B_row

    // Inner j loop: vector + scalar
    movq %rbp, %rdx        // j counter (total)
    xorq %rsi, %rsi        // j index

.Lj_vec:
    cmpq $4, %rdx
    jb .Lj_scalar_start
    vmovupd (%r10,%rsi,8), %ymm0       // C[j..j+3]
    vmovupd (%rcx,%rsi,8), %ymm1       // B[j..j+3]
    vmulpd %ymm14, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rsi,8)
    subq $4, %rdx
    addq $4, %rsi
    jmp .Lj_vec

.Lj_scalar_start:
    xorq %rax, %rax
.Lj_scalar:
    cmpq %rdx, %rax
    jae .Lnext_k
    movsd (%r10,%rsi,8), %xmm0
    movsd (%rcx,%rsi,8), %xmm1
    mulsd %xmm14, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r10,%rsi,8)
    incq %rsi
    incq %rax
    jmp .Lj_scalar

.Lnext_k:
    incq %r8
    jmp .Lk_loop

.Lnext_i:
    incq %r9
    jmp .Li_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
