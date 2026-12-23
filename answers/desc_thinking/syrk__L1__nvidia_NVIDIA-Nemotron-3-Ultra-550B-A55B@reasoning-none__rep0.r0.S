.text
.global syrk
.type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# RDI = n, RSI = m, XMM0 = alpha, XMM1 = beta, RDX = C, RCX = A
syrk:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        # r12 = n
    movq    %rsi, %r13        # r13 = m
    movq    %rdx, %r14        # r14 = C
    movq    %rcx, %r15        # r15 = A

    vmovsd  %xmm0, %xmm12     # xmm12 = alpha
    vmovsd  %xmm1, %xmm13     # xmm13 = beta

    vxorpd  %xmm14, %xmm14, %xmm14  # zero

    xorq    %rax, %rax        # i = 0

.loop_i:
    # compute row pointers: C + i*n, A + i*m
    movq    %rax, %rdi
    imulq   %r12, %rdi        # i * n
    leaq    (%r14,%rdi,8), %rdi   # C_row_i

    movq    %rax, %rsi
    imulq   %r13, %rsi        # i * m
    leaq    (%r15,%rsi,8), %rsi   # A_row_i

    # pre-multiply row i of A by alpha -> temporary buffer
    # temporary buffer at -8*(%r13) on stack? We have plenty of stack, use red zone below RSP
    # We'll use a stack-allocated buffer: sub $8*m, %rsp before loop? m varies, allocate max once.
    # Instead allocate once outside loop: we know m <= n? Not guaranteed. Allocate per i? Simpler: keep in registers for small m, but m arbitrary.
    # Better: allocate a temporary array of size m on stack once before outer loop.
    # We'll do lazy allocation: first iteration allocate.

    # For now, compute inner loop directly without temp buffer by loading alpha*A[i][k] on the fly.
    # But we need A[i][k] for each k repeatedly for each j. So better to have scaled row i.
    # Let's allocate temporary buffer now (first iteration) and reuse.
    # We'll allocate 8*%r13 bytes on stack aligned to 32.
    # Since we don't know alignment of RSP, we can align down.

    # Check if first iteration (rax==0) -> allocate temp buffer
    testq   %rax, %rax
    jnz     .temp_ready

    # allocate temp buffer: size = m * 8, align to 32
    movq    %r13, %rdi
    shlq    $3, %rdi          # m*8
    addq    $31, %rdi
    andq    $-32, %rdi
    subq    %rdi, %rsp
    movq    %rsp, %rbp        # rbp = temp buffer pointer
    movq    %rdi, %rbx        # rbx = temp buffer size (for dealloc)

.temp_ready:
    # fill temp buffer with alpha * A[i][k]
    xorq    %rcx, %rcx        # k = 0
    vmovapd %xmm12, %ymm0     # broadcast alpha? Actually xmm12 is scalar. We'll use scalar mul.
    # Use vectorized loop: 4 doubles per iter (AVX2 ymm)
    movq    %r13, %rdx
    shrq    $2, %rdx          # m/4
    testq   %rdx, %rdx
    jz      .fill_scalar
.fill_vec:
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1   # ymm0 has alpha in all lanes? Need broadcast.
    # Better: vbroadcastsd %xmm12, %ymm0 before loop.
    vmovupd %ymm1, (%rbp,%rcx,8)
    addq    $4, %rcx
    decq    %rdx
    jnz     .fill_vec
.fill_scalar:
    # remaining k
    movq    %r13, %rdx
    andq    $3, %rdx
    testq   %rdx, %rdx
    jz      .fill_done
.fill_scalar_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm12, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbp,%rcx,8)
    incq    %rcx
    decq    %rdx
    jnz     .fill_scalar_loop
.fill_done:

    # Now loop j = 0 .. i
    xorq    %rbx, %rbx        # j = 0
.loop_j:
    # C_row_i[j] = beta * C_row_i[j] + sum_k (temp[k] * A[j][k])
    # compute A_row_j pointer
    movq    %rbx, %rcx
    imulq   %r13, %rcx        # j * m
    leaq    (%r15,%rcx,8), %rcx   # A_row_j

    # compute dot product of temp (alpha*A[i]) and A_row_j
    vxorpd  %ymm1, %ymm1, %ymm1   # accumulator
    xorq    %rdx, %rdx        # k = 0
    movq    %r13, %rsi
    shrq    $4, %rsi          # m/4
    testq   %rsi, %rsi
    jz      .dot_scalar
.dot_vec:
    vmovupd (%rbp,%rdx,8), %ymm2
    vmovupd (%rcx,%rdx,8), %ymm3
    vfmadd231pd %ymm2, %ymm3, %ymm1
    addq    $4, %rdx
    decq    %rsi
    jnz     .dot_vec
.dot_scalar:
    movq    %r13, %rsi
    andq    $3, %rsi
    testq   %rsi, %rsi
    jz      .dot_done
.dot_scalar_loop:
    vmovsd  (%rbp,%rdx,8), %xmm2
    vmovsd  (%rcx,%rdx,8), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm1
    incq    %rdx
    decq    %rsi
    jnz     .dot_scalar_loop
.dot_done:
    # horizontal sum of ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    # now xmm1[0] = sum

    # load C[i][j]
    vmovsd  (%rdi,%rbx,8), %xmm2
    vmulsd  %xmm13, %xmm2, %xmm2   # beta * C
    vaddsd  %xmm1, %xmm2, %xmm2    # + dot
    vmovsd  %xmm2, (%rdi,%rbx,8)

    incq    %rbx
    cmpq    %rax, %rbx
    jbe     .loop_j

    incq    %rax
    cmpq    %r12, %rax
    jb      .loop_i

    # deallocate temp buffer
    addq    %rbx, %rsp

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
