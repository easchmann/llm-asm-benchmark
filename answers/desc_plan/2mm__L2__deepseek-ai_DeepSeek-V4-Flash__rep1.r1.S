.globl mm2
.text

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)

mm2:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    subq $88, %rsp

    # Save arguments in callee-saved registers
    movq %rdi, %rbx          # ni
    movq %rsi, %r12          # nj
    movq %rdx, %r13          # nk
    movq %rcx, %r14          # nl
    movq %r8, %r15           # tmp pointer

    # Stack args after subq $88:
    # B at 8(%rsp)? Actually we pushed 6 regs, so RSP+88 is first stack arg.
    # Let's compute offsets later.
    # Original RSP+8 was B, RSP+16 C, RSP+24 D.
    # After 6 pushes + 88 sub, effective offset from current RSP:
    # original RSP+8  -> current RSP + 8 + 48 + 88 = +144? Wait easier: 
    # We can compute: original RSP+8 is now at (current RSP + 88 + 48 + 8) = current+144.
    # But we'll just load them after sub correctly.

    movq 144(%rsp), %rax     # B
    movq %rax, 0(%rsp)
    movq 152(%rsp), %rax     # C
    movq %rax, 8(%rsp)
    movq 160(%rsp), %rax     # D
    movq %rax, 16(%rsp)

    movsd %xmm0, 24(%rsp)    # alpha
    movsd %xmm1, 32(%rsp)    # beta

    # Save A pointer (originally in %r9, but we need it later)
    movq %r9, 40(%rsp)       # A

    # Compute strides in bytes
    movq %r12, %rax
    shlq $3, %rax            # nj*8
    movq %rax, 48(%rsp)      # stride_j_bytes

    movq %r13, %rax
    shlq $3, %rax            # nk*8
    movq %rax, 56(%rsp)      # stride_k_bytes

    movq %r14, %rax
    shlq $3, %rax            # nl*8
    movq %rax, 64(%rsp)      # stride_l_bytes

    # ---------- Phase 1: tmp = alpha * A * B ----------
    xorq %r9, %r9            # i = 0
.L1_outer_i:
    cmpq %rbx, %r9
    jge .L1_done_i

    # row_A = A + i*nk*8
    movq %r9, %rax
    imulq 56(%rsp), %rax     # i*nk*8
    movq 40(%rsp), %rcx
    addq %rcx, %rax
    movq %rax, 72(%rsp)      # current A row pointer

    # row_tmp = tmp + i*nj*8
    movq %r9, %rax
    imulq 48(%rsp), %rax     # i*nj*8
    addq %r15, %rax
    movq %rax, 80(%rsp)      # current tmp row pointer

    # j block loop (vector, 4 columns at a time)
    movq %r12, %r10
    shrq $2, %r10            # nj/4
    testq %r10, %r10
    je .L1_scalar_start
    xorq %r11, %r11          # j_block index

.L1_vec_jloop:
    # zero accumulators
    vxorpd %ymm0, %ymm0, %ymm0

    # base = Arow + 0 (k=0)
    movq 72(%rsp), %rax      # Arow pointer
    movq 0(%rsp), %rbp       # B pointer

    # For this j block, compute B + k*nj*8 + j*8, but we loop k inside.
    xorq %rdx, %rdx          # k = 0
    movq %r11, %rdi
    shlq $3, %rdi            # j*8 (since j = r11*4)
    # Actually j = r11*4, so j*8 = r11*32
    leaq (%r11,%r11,4), %rsi # r11*5
    shlq $5, %rsi            # r11*160? That's wrong. Better compute j*8 = r11*32.
    movq %r11, %rsi
    shlq $5, %rsi            # r11*32 (since 4*8=32)
    addq %rsi, %rdi          # rdi = j*8

.L1_vec_kloop:
    # load A[i][k] scalar
    movsd (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm3

    # load B[k][j..j+3] : B + k*nj*8 + j*8
    movq %rdx, %rcx
    imulq 48(%rsp), %rcx     # k*nj*8
    addq %rcx, %rdi
    movq 0(%rsp), %rcx
    addq %rcx, %rdi
    vmovupd (%rdi), %ymm4

    vfmadd231pd %ymm3, %ymm4, %ymm0

    addq $8, %rax            # A[i][k+1]
    incq %rdx
    cmpq %r13, %rdx
    jl .L1_vec_kloop

    # scale by alpha
    movsd 24(%rsp), %xmm5
    vbroadcastsd %xmm5, %ymm5
    vmulpd %ymm5, %ymm0, %ymm0

    # store to tmp[i][j..j+3]
    movq 80(%rsp), %rax
    addq %rsi, %rax          # j*8
    vmovupd %ymm0, (%rax)

    incq %r11
    cmpq %r10, %r11
    jl .L1_vec_jloop

.L1_scalar_start:
    # scalar tail for j = nj - (nj%4) .. nj-1
    movq %r12, %rax
    andq $3, %rax            # remainder
    movq %r12, %r10
    subq %rax, %r10          # start_j = nj - rem
    cmpq %r12, %r10
    jge .L1_next_i

.L1_scalar_jloop:
    # acc = 0
    vxorpd %xmm0, %xmm0, %xmm0
    movq 72(%rsp), %rax      # A row
    xorq %rdx, %rdx          # k
    movq %r10, %rdi
    shlq $3, %rdi            # j*8
.L1_scalar_kloop:
    movsd (%rax), %xmm1
    # B[k][j] : B + k*nj*8 + j*8
    movq %rdx, %rcx
    imulq 48(%rsp), %rcx
    addq %rcx, %rdi
    movq 0(%rsp), %rcx
    addq %rcx, %rdi
    movsd (%rdi), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rax
    incq %rdx
    cmpq %r13, %rdx
    jl .L1_scalar_kloop

    # scale by alpha
    mulsd 24(%rsp), %xmm0
    # store
    movq 80(%rsp), %rax
    addq %r10, %rax
    shlq $3, %rax
    # wait, already shifted? Actually above computed j*8.
    # easier: use rdi already = j*8? But we changed rdi inside loop. Recompute.
    movq %r10, %rdi
    shlq $3, %rdi
    movq 80(%rsp), %rax
    addq %rdi, %rax
    movsd %xmm0, (%rax)

    incq %r10
    cmpq %r12, %r10
    jl .L1_scalar_jloop

.L1_next_i:
    incq %r9
    jmp .L1_outer_i
.L1_done_i:

    # ---------- Phase 2: D = tmp * C + beta * D ----------
    xorq %r9, %r9            # i = 0
.L2_outer_i:
    cmpq %rbx, %r9
    jge .L2_done_i

    # row_tmp = tmp + i*nj*8
    movq %r9, %rax
    imulq 48(%rsp), %rax
    addq %r15, %rax
    movq %rax, 72(%rsp)      # tmp row

    # row_D = D + i*nl*8
    movq %r9, %rax
    imulq 64(%rsp), %rax
    movq 16(%rsp), %rcx
    addq %rcx, %rax
    movq %rax, 80(%rsp)      # D row

    # l block loop (vector, 4 at a time)
    movq %r14, %r10
    shrq $2, %r10            # nl/4
    testq %r10, %r10
    je .L2_scalar_start
    xorq %r11, %r11          # l_block

.L2_vec_jloop:
    # zero accumulators
    vxorpd %ymm0, %ymm0, %ymm0

    # for j = 0..nj-1
    xorq %rdx, %rdx          # j
    movq 72(%rsp), %rax      # tmp row pointer
    movq 8(%rsp), %rbp       # C pointer
    movq %r11, %rdi
    shlq $5, %rdi            # l*8 (since l = r11*4)

.L2_vec_kloop:
    # broadcast tmp[i][j]
    movsd (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm3

    # load C[j][l..l+3] : C + j*nl*8 + l*8
    movq %rdx, %rcx
    imulq 64(%rsp), %rcx     # j*nl*8
    addq %rcx, %rdi
    movq 8(%rsp), %rcx
    addq %rcx, %rdi
    vmovupd (%rdi), %ymm4

    vfmadd231pd %ymm3, %ymm4, %ymm0

    addq $8, %rax            # next tmp[i][j]
    incq %rdx
    cmpq %r12, %rdx
    jl .L2_vec_kloop

    # acc = tmp*C (no alpha here because tmp already scaled)
    # load D[i][l..l+3]
    movq 80(%rsp), %rax
    addq %rdi, %rax          # but rdi now points to C row end; we need l*8.
    # Better recompute l*8:
    movq %r11, %rdi
    shlq $5, %rdi
    addq %rdi, %rax          # D + l*8
    vmovupd (%rax), %ymm5

    # beta * D
    movsd 32(%rsp), %xmm6
    vbroadcastsd %xmm6, %ymm6
    vmulpd %ymm6, %ymm5, %ymm5

    # add acc
    vaddpd %ymm0, %ymm5, %ymm0

    # store
    vmovupd %ymm0, (%rax)

    incq %r11
    cmpq %r10, %r11
    jl .L2_vec_jloop

.L2_scalar_start:
    # scalar tail for l = nl - (nl%4) .. nl-1
    movq %r14, %rax
    andq $3, %rax            # rem
    movq %r14, %r10
    subq %rax, %r10          # start_l
    cmpq %r14, %r10
    jge .L2_next_i

.L2_scalar_l:
    # acc = 0
    vxorpd %xmm0, %xmm0, %xmm0
    movq 72(%rsp), %rax      # tmp row
    xorq %rdx, %rdx          # j
    movq %r10, %rdi
    shlq $3, %rdi            # l*8
.L2_scalar_j:
    movsd (%rax), %xmm1
    # C[j][l] : C + j*nl*8 + l*8
    movq %rdx, %rcx
    imulq 64(%rsp), %rcx
    addq %rcx, %rdi
    movq 8(%rsp), %rcx
    addq %rcx, %rdi
    movsd (%rdi), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rax
    incq %rdx
    cmpq %r12, %rdx
    jl .L2_scalar_j

    # D[i][l] = acc + beta * D[i][l]
    movq 80(%rsp), %rax
    movq %r10, %rdi
    shlq $3, %rdi
    addq %rdi, %rax
    movsd (%rax), %xmm3
    mulsd 32(%rsp), %xmm3
    addsd %xmm0, %xmm3
    movsd %xmm3, (%rax)

    incq %r10
    cmpq %r14, %r10
    jl .L2_scalar_l

.L2_next_i:
    incq %r9
    jmp .L2_outer_i
.L2_done_i:

    addq $88, %rsp
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
