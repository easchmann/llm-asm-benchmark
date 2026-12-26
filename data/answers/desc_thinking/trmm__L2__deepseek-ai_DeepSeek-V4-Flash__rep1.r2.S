.text
.globl trmm
.type trmm, @function

// void trmm(long m, long n, double alpha, const double *A, double *B)
// rdi=m, rsi=n, rdx=alpha, rcx=A, r8=B

trmm:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Save parameters
    movq %rdi, %r9          // m
    movq %rsi, %r10         // n
    vmovsd %xmm0, %xmm10    // save alpha (this is a register-to-register move)

    // Precompute strides
    movq %r10, %rax
    shlq $3, %rax
    movq %rax, %r11         // r11 = n*8 (B row stride)

    movq %r9, %rax
    shlq $3, %rax
    movq %rax, %r12         // r12 = m*8 (A row stride)

    // i = m-1
    leaq -1(%r9), %r13

.Lloop_i:
    cmpq $0, %r13
    jl .Lend

    // address of B[i] -> r14
    movq %r8, %r14
    movq %r13, %rax
    imulq %r10, %rax
    shlq $3, %rax
    addq %rax, %r14

    // k = i+1
    movq %r13, %r15
    incq %r15

.Lloop_k:
    cmpq %r9, %r15
    jge .Ldone_k

    // load A[k][i] (note: A is row-major, element (k,i) at index k*m + i)
    movq %rcx, %rax
    movq %r15, %rbx
    imulq %r12, %rbx           // rbx = k * m * 8
    addq %rbx, %rax
    movq %r13, %rbx
    shlq $3, %rbx              // rbx = i * 8
    addq %rbx, %rax
    vmovsd (%rax), %xmm1

    // alpha * A[k][i]
    vmulsd %xmm10, %xmm1, %xmm2
    vbroadcastsd %xmm2, %ymm2

    // address of B[k] -> rax
    movq %r8, %rax
    movq %r15, %rbx
    imulq %r10, %rbx
    shlq $3, %rbx
    addq %rbx, %rax

    // vectorized loop over columns (4 at a time)
    xorq %rcx, %rcx         // column index j
.Lloop_j_vec:
    cmpq %r10, %rcx
    jge .Lloop_j_scalar_prepare

    leaq (%r14,%rcx,8), %rbx     // &B[i][j]
    leaq (%rax,%rcx,8), %rdx     // &B[k][j]

    vmovupd (%rbx), %ymm3        // B[i][j..j+3]
    vmovupd (%rdx), %ymm4        // B[k][j..j+3]
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%rbx)

    addq $4, %rcx
    jmp .Lloop_j_vec

.Lloop_j_scalar_prepare:
    // scalar tail
.Lloop_j_scalar:
    cmpq %r10, %rcx
    jge .Ldone_j

    leaq (%r14,%rcx,8), %rbx     // &B[i][j]
    leaq (%rax,%rcx,8), %rdx     // &B[k][j]
    vmovsd (%rbx), %xmm3
    vmovsd (%rdx), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%rbx)

    incq %rcx
    jmp .Lloop_j_scalar

.Ldone_j:
    incq %r15
    jmp .Lloop_k

.Ldone_k:
    // scale B[i][j] *= alpha for all j
    xorq %rcx, %rcx
.Lscale_vec:
    cmpq %r10, %rcx
    jge .Lscale_scalar_prepare

    leaq (%r14,%rcx,8), %rbx
    vmovupd (%rbx), %ymm3
    vmulpd %ymm10, %ymm3, %ymm3
    vmovupd %ymm3, (%rbx)

    addq $4, %rcx
    jmp .Lscale_vec

.Lscale_scalar_prepare:
.Lscale_scalar:
    cmpq %r10, %rcx
    jge .Lscale_done

    leaq (%r14,%rcx,8), %rbx
    vmovsd (%rbx), %xmm3
    vmulsd %xmm10, %xmm3, %xmm3
    vmovsd %xmm3, (%rbx)

    incq %rcx
    jmp .Lscale_scalar

.Lscale_done:
    decq %r13
    jmp .Lloop_i

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size trmm, .-trmm
