.section .text
.globl gemm
.type gemm, @function
gemm:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments to callee-saved registers
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # C base
    # %r8 = A base, %r9 = B base (already in place per ABI)
    # %xmm0 = alpha, %xmm1 = beta

    # Compute strides in bytes (nj*8, nk*8)
    leaq (%r13,%r13,7), %r10   # stride_C = stride_B = nj * 8
    leaq (%r14,%r14,7), %r11   # stride_A = nk * 8

    # Broadcast beta to YMM3 for vector scaling of C
    vbroadcastsd %xmm1, %ymm3

    # Outer loop initialization
    xorq %rbx, %rbx            # i = 0
    movq %r15, %rdi            # C_i = C base
    movq %r8, %rsi             # A_i = A base

.Lloop_i:
    # ----- Step 1: Scale row i of C by beta -----
    xorq %rax, %rax            # byte offset = 0
    movq %r13, %r8             # nj
    shrq $2, %r8               # vector iterations = nj / 4
    jz .Lscale_rem

.Lscale_vec:
    vmovupd (%rdi,%rax), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%rax)
    addq $32, %rax
    decq %r8
    jnz .Lscale_vec

.Lscale_rem:
    movq %r13, %r8
    andq $3, %r8               # remainder = nj % 4
    jz .Lscale_done

.Lscale_scalar:
    vmovsd (%rdi,%rax), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%rdi,%rax)
    addq $8, %rax
    decq %r8
    jnz .Lscale_scalar

.Lscale_done:
    # ----- Step 2: Rank-1 updates for this row -----
    movq %rsi, %rcx            # A_ik_ptr = A_i
    movq %r9, %rdx             # B_k = B base
    xorq %rbp, %rbp            # k = 0

.Lloop_k:
    # Load A[i][k], compute factor = alpha * A[i][k], broadcast to YMM2
    vmovsd (%rcx), %xmm2
    addq $8, %rcx              # advance A_ik_ptr for next k
    vmulsd %xmm0, %xmm2, %xmm2 # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2  # broadcast factor to all 4 lanes

    # Vector loop over j (4 doubles per iteration)
    xorq %rax, %rax            # byte offset = 0
    movq %r13, %r8             # nj
    shrq $2, %r8               # vector iterations
    jz .Lk_rem

.Lk_vec:
    vmovupd (%rdx,%rax), %ymm4     # load B[k][j:j+4]
    vmovupd (%rdi,%rax), %ymm5     # load C[i][j:j+4]
    vmulpd %ymm2, %ymm4, %ymm4     # factor * B
    vaddpd %ymm4, %ymm5, %ymm5     # C += ...
    vmovupd %ymm5, (%rdi,%rax)     # store
    addq $32, %rax
    decq %r8
    jnz .Lk_vec

.Lk_rem:
    movq %r13, %r8
    andq $3, %r8               # remainder
    jz .Lk_done

.Lk_scalar:
    vmovsd (%rdx,%rax), %xmm4     # B[k][j]
    vmovsd (%rdi,%rax), %xmm5     # C[i][j]
    vmulsd %xmm2, %xmm4, %xmm4    # factor * B (low 64 bits of xmm2)
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%rdi,%rax)
    addq $8, %rax
    decq %r8
    jnz .Lk_scalar

.Lk_done:
    addq %r10, %rdx            # B_k += stride_B
    incq %rbp
    cmpq %r14, %rbp
    jl .Lloop_k

    # Advance to next row
    addq %r10, %rdi            # C_i += stride_C
    addq %r11, %rsi            # A_i += stride_A
    incq %rbx
    cmpq %r12, %rbx
    jl .Lloop_i

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
