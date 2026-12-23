.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load B, C, D from stack (after 6 pushes, they are at 56, 64, 72(%rsp))
    movq 56(%rsp), %r10      # B
    movq 64(%rsp), %r11      # C
    movq 72(%rsp), %r12      # D

    # Broadcast beta to ymm3 for phase 2 scaling
    vbroadcastsd %xmm1, %ymm3

    # ------------------------------------------------------------
    # Phase 1: tmp = alpha * A * B
    # ------------------------------------------------------------
    movq %r8, %r13           # r13 = tmp base
    movq %r9, %r14           # r14 = A base
    movq %rsi, %r9           # r9 = nj
    andq $-4, %r9            # r9 = nj & -4 (vector loop bound)
    xorq %rbx, %rbx          # rbx = i = 0
    testq %rdi, %rdi
    jz .Lphase1_done

.Lphase1_i_loop:
    # Zero tmp row i (size nj)
    vxorpd %ymm4, %ymm4, %ymm4        # ymm4 = 0
    xorq %rax, %rax
    testq %r9, %r9
    jz .Lphase1_zero_scalar
.Lphase1_zero_vec:
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    cmpq %r9, %rax
    jne .Lphase1_zero_vec
.Lphase1_zero_scalar:
    cmpq %rsi, %rax
    jge .Lphase1_zero_done
.Lphase1_zero_scalar_loop:
    vmovsd %xmm4, (%r13,%rax,8)
    addq $1, %rax
    cmpq %rsi, %rax
    jne .Lphase1_zero_scalar_loop
.Lphase1_zero_done:

    # Loop over k (0 .. nk-1)
    movq %r10, %r15           # r15 = B base (row 0)
    xorq %rbp, %rbp           # rbp = k = 0
    testq %rdx, %rdx
    jz .Lphase1_k_done
.Lphase1_k_loop:
    # s = alpha * A[i][k]
    vmovsd (%r14,%rbp,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Vector loop over j (step 4)
    xorq %rax, %rax
    testq %r9, %r9
    jz .Lphase1_j_scalar
.Lphase1_j_vec:
    vmovupd (%r15,%rax,8), %ymm4        # load B[k][j:j+3]
    vmulpd %ymm2, %ymm4, %ymm4          # multiply by s -> product in ymm4
    vmovupd (%r13,%rax,8), %ymm5        # load tmp[i][j:j+3]
    vaddpd %ymm4, %ymm5, %ymm5          # accumulate
    vmovupd %ymm5, (%r13,%rax,8)        # store back
    addq $4, %rax
    cmpq %r9, %rax
    jne .Lphase1_j_vec
.Lphase1_j_scalar:
    # Scalar tail for j
    cmpq %rsi, %rax
    jge .Lphase1_j_done
.Lphase1_j_scalar_loop:
    vmovsd (%r15,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4          # product
    vmovsd (%r13,%rax,8), %xmm5         # load tmp
    vaddsd %xmm4, %xmm5, %xmm5          # accumulate
    vmovsd %xmm5, (%r13,%rax,8)         # store
    addq $1, %rax
    cmpq %rsi, %rax
    jne .Lphase1_j_scalar_loop
.Lphase1_j_done:

    # Next k
    addq $1, %rbp
    leaq (%r15,%rsi,8), %r15            # r15 += 8*nj (next B row)
    cmpq %rdx, %rbp
    jne .Lphase1_k_loop
.Lphase1_k_done:

    # Next i
    leaq (%r13,%rsi,8), %r13            # r13 += 8*nj (next tmp row)
    leaq (%r14,%rdx,8), %r14            # r14 += 8*nk (next A row)
    addq $1, %rbx
    cmpq %rdi, %rbx
    jne .Lphase1_i_loop

.Lphase1_done:

    # ------------------------------------------------------------
    # Phase 2: D = beta * D + tmp * C
    # ------------------------------------------------------------
    movq %r8, %r13           # r13 = tmp base
    movq %r12, %r14          # r14 = D base
    movq %rcx, %r9           # r9 = nl
    andq $-4, %r9            # r9 = nl & -4
    xorq %rbx, %rbx          # rbx = i = 0
    testq %rdi, %rdi
    jz .Lphase2_done

.Lphase2_i_loop:
    # Scale D row i by beta
    xorq %rax, %rax
    testq %r9, %r9
    jz .Lphase2_scale_scalar
.Lphase2_scale_vec:
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    cmpq %r9, %rax
    jne .Lphase2_scale_vec
.Lphase2_scale_scalar:
    cmpq %rcx, %rax
    jge .Lphase2_scale_done
.Lphase2_scale_scalar_loop:
    vmovsd (%r14,%rax,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    addq $1, %rax
    cmpq %rcx, %rax
    jne .Lphase2_scale_scalar_loop
.Lphase2_scale_done:

    # Loop over j (0 .. nj-1)
    movq %r11, %r15           # r15 = C base (row 0)
    xorq %rbp, %rbp           # rbp = j = 0
    testq %rsi, %rsi
    jz .Lphase2_j_done
.Lphase2_j_loop:
    # Load tmp[i][j] and broadcast
    vmovsd (%r13,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Vector loop over l (step 4)
    xorq %rax, %rax
    testq %r9, %r9
    jz .Lphase2_l_scalar
.Lphase2_l_vec:
    vmovupd (%r15,%rax,8), %ymm4        # load C[j][l:l+3]
    vmulpd %ymm2, %ymm4, %ymm4          # multiply by tmp[i][j] -> product in ymm4
    vmovupd (%r14,%rax,8), %ymm5        # load D[i][l:l+3]
    vaddpd %ymm4, %ymm5, %ymm5          # accumulate
    vmovupd %ymm5, (%r14,%rax,8)        # store back
    addq $4, %rax
    cmpq %r9, %rax
    jne .Lphase2_l_vec
.Lphase2_l_scalar:
    # Scalar tail for l
    cmpq %rcx, %rax
    jge .Lphase2_l_done
.Lphase2_l_scalar_loop:
    vmovsd (%r15,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4          # product
    vmovsd (%r14,%rax,8), %xmm5         # load D
    vaddsd %xmm4, %xmm5, %xmm5          # accumulate
    vmovsd %xmm5, (%r14,%rax,8)         # store
    addq $1, %rax
    cmpq %rcx, %rax
    jne .Lphase2_l_scalar_loop
.Lphase2_l_done:

    # Next j
    addq $1, %rbp
    leaq (%r15,%rcx,8), %r15            # r15 += 8*nl (next C row)
    cmpq %rsi, %rbp
    jne .Lphase2_j_loop
.Lphase2_j_done:

    # Next i
    leaq (%r13,%rsi,8), %r13            # r13 += 8*nj (next tmp row)
    leaq (%r14,%rcx,8), %r14            # r14 += 8*nl (next D row)
    addq $1, %rbx
    cmpq %rdi, %rbx
    jne .Lphase2_i_loop

.Lphase2_done:

    # Epilogue
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
