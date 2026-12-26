# gemm.S - AVX2 implementation of GEMM: C = alpha*A*B + beta*C
# A: ni x nk, B: nk x nj, C: ni x nj (row-major, double)
# System V AMD64 ABI: ni(rdi), nj(rsi), nk(rdx), alpha(xmm0), beta(xmm1), C(rcx), A(r8), B(r9)

.section .text
.global gemm
.type gemm, @function
.align 16

gemm:
    # Prologue: save callee-saved registers and set up stack frame
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp                # space for nk8 and nj8 (8 bytes each)

    # Save arguments into callee-saved registers
    mov %rdi, %r12               # ni
    mov %rsi, %r13               # nj
    mov %rdx, %r14               # nk
    mov %rcx, %r15               # C
    mov %r8, %rbx                # A
    mov %r9, %rbp                # B

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm6    # ymm6 = alpha
    vbroadcastsd %xmm1, %ymm7    # ymm7 = beta

    # Precompute nk*8 and nj*8 on stack
    mov %r14, %rax
    shl $3, %rax                 # nk * 8
    mov %rax, (%rsp)             # nk8
    mov %r13, %rax
    shl $3, %rax                 # nj * 8
    mov %rax, 8(%rsp)            # nj8

    # Outer loop over i (rows of A and C)
    xor %rdi, %rdi               # i = 0
.Lloop_i:
    cmp %rdi, %r12
    jge .Lend_i

    # Compute i*nk and i*nj
    mov %rdi, %rax
    imul %r14, %rax
    mov %rax, %r10               # r10 = i*nk
    mov %rdi, %rax
    imul %r13, %rax
    mov %rax, %r11               # r11 = i*nj

    # C_row_base = C + i*nj*8
    lea (%r15, %r11, 8), %r8     # r8 = C_row_base

    # Load nj8 for B stride
    mov 8(%rsp), %r9             # r9 = nj8

    # Middle loop over j (columns of B and C) - vectorized by 4
    xor %rsi, %rsi               # j = 0
    mov %r13, %rax
    and $~3, %rax                # largest multiple of 4 <= nj
    test %rax, %rax
    jz .Lscalar_j_loop

.Lvec_j_loop:
    cmp %rax, %rsi
    jge .Lscalar_j_loop

    # Load C[i, j:j+4] and scale by beta
    vmovupd (%r8, %rsi, 8), %ymm0
    vmulpd %ymm7, %ymm0, %ymm0   # C *= beta

    # Inner loop over k (columns of A / rows of B) - vectorized by 4
    xor %rdx, %rdx               # k = 0
    mov %r14, %rax
    and $~3, %rax                # largest multiple of 4 <= nk
    test %rax, %rax
    jz .Lk_remainder

.Lk_loop4:
    cmp %rax, %rdx
    jge .Lk_remainder

    # Load 4 rows of B (k, k+1, k+2, k+3) at columns j..j+3
    mov %rdx, %rax
    imul %r9, %rax               # k * nj8
    lea (%rbp, %rax), %rax       # rax = B_row_base for k
    vmovupd (%rax, %rsi, 8), %ymm2
    add %r9, %rax
    vmovupd (%rax, %rsi, 8), %ymm3
    add %r9, %rax
    vmovupd (%rax, %rsi, 8), %ymm4
    add %r9, %rax
    vmovupd (%rax, %rsi, 8), %ymm5

    # Load 4 elements of A[i, k..k+3] (strided by 8 within row)
    lea (%rbx, %r10, 8), %rax    # rax = A + i*nk*8
    lea (%rax, %rdx, 8), %rax    # rax = &A[i][k]
    vbroadcastsd (%rax), %ymm8
    add $8, %rax                 # move to next column (k+1)
    vbroadcastsd (%rax), %ymm9
    add $8, %rax
    vbroadcastsd (%rax), %ymm10
    add $8, %rax
    vbroadcastsd (%rax), %ymm11

    # Scale A elements by alpha
    vmulpd %ymm6, %ymm8, %ymm8
    vmulpd %ymm6, %ymm9, %ymm9
    vmulpd %ymm6, %ymm10, %ymm10
    vmulpd %ymm6, %ymm11, %ymm11

    # Multiply with B rows and accumulate into C
    vmulpd %ymm8, %ymm2, %ymm8
    vaddpd %ymm8, %ymm0, %ymm0
    vmulpd %ymm9, %ymm3, %ymm9
    vaddpd %ymm9, %ymm0, %ymm0
    vmulpd %ymm10, %ymm4, %ymm10
    vaddpd %ymm10, %ymm0, %ymm0
    vmulpd %ymm11, %ymm5, %ymm11
    vaddpd %ymm11, %ymm0, %ymm0

    add $4, %rdx
    jmp .Lk_loop4

.Lk_remainder:
    # Process remaining k (nk % 4) for this 4-column tile
    cmp %rdx, %r14
    jle .Lend_k_cleanup
.Lk_scalar_loop:
    # Load one row of B (4 columns)
    mov %rdx, %rax
    imul %r9, %rax
    lea (%rbp, %rax), %rax
    vmovupd (%rax, %rsi, 8), %ymm2
    # Load one element of A
    lea (%rbx, %r10, 8), %rax
    lea (%rax, %rdx, 8), %rax
    vbroadcastsd (%rax), %ymm3
    vmulpd %ymm6, %ymm3, %ymm3
    vmulpd %ymm3, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    inc %rdx
    cmp %rdx, %r14
    jl .Lk_scalar_loop
.Lend_k_cleanup:

    # Store C tile
    vmovupd %ymm0, (%r8, %rsi, 8)

    add $4, %rsi
    jmp .Lvec_j_loop

.Lscalar_j_loop:
    # Process remaining columns (nj % 4) one by one
    cmp %rsi, %r13
    jge .Lend_j_loop
.Lj_scalar_loop:
    # Load C[i, j]
    vmovsd (%r8, %rsi, 8), %xmm0
    vmulsd %xmm7, %xmm0, %xmm0   # scale by beta

    # Scalar k loop
    xor %rdx, %rdx
.Lk_scalar_j:
    cmp %rdx, %r14
    jge .Lend_k_scalar_j
    # Load A[i, k]
    lea (%rbx, %r10, 8), %rax
    lea (%rax, %rdx, 8), %rax
    vmovsd (%rax), %xmm1
    # Load B[k, j]
    mov %rdx, %rax
    imul %r9, %rax
    lea (%rbp, %rax), %rax
    vmovsd (%rax, %rsi, 8), %xmm2
    # Multiply and accumulate
    vmulsd %xmm6, %xmm1, %xmm1   # alpha * A
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    inc %rdx
    jmp .Lk_scalar_j
.Lend_k_scalar_j:
    # Store C[i, j]
    vmovsd %xmm0, (%r8, %rsi, 8)
    inc %rsi
    cmp %rsi, %r13
    jl .Lj_scalar_loop

.Lend_j_loop:
    inc %rdi
    jmp .Lloop_i

.Lend_i:
    # Epilogue
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size gemm, .-gemm
