.text
.globl gemm
.type gemm,@function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#            double *C, const double *A, const double *B)
#
# rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
# rcx = C, r8 = A, r9 = B

gemm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r12        # r12 = ni
    movq %rsi, %r13        # r13 = nj
    movq %rdx, %r14        # r14 = nk
    movq %rcx, %r15        # r15 = rowC pointer (C + i*nj), advanced per i
    movq %r8,  %rbx        # rbx = rowA base (A), indexed by k each i
    # r9 already holds B (constant base pointer, never modified)

    vbroadcastsd %xmm0, %ymm0   # ymm0 = [alpha,alpha,alpha,alpha]; xmm0 low lane = alpha
    vbroadcastsd %xmm1, %ymm1   # ymm1 = [beta,beta,beta,beta];   xmm1 low lane = beta

    xorq %rcx, %rcx        # rcx = i = 0

i_loop:
    cmpq %r12, %rcx
    jge  i_done

    # ---- C[i, :] *= beta ----
    movq %r15, %rax         # rax = scratch pointer into rowC
    movq %r13, %rdx         # rdx = remaining j count

scale_vec:
    cmpq $4, %rdx
    jl   scale_tail
    vmovupd (%rax), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    addq $32, %rax
    subq $4, %rdx
    jmp  scale_vec

scale_tail:
    cmpq $0, %rdx
    je   scale_done
    vmovsd (%rax), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rax)
    addq $8, %rax
    decq %rdx
    jmp  scale_tail

scale_done:
    xorq %r8, %r8           # r8 = k = 0

k_loop:
    cmpq %r14, %r8
    jge  k_done

    vmovsd (%rbx, %r8, 8), %xmm2    # xmm2 = A[i*nk + k]
    vmulsd %xmm0, %xmm2, %xmm2      # xmm2 = alpha * A[i,k]
    vbroadcastsd %xmm2, %ymm4       # ymm4 = broadcast(alpha * A[i,k])

    movq %r8, %rax
    imulq %r13, %rax                # rax = k * nj
    leaq (%r9, %rax, 8), %r11       # r11 = rowB = B + k*nj

    movq %r15, %rax                 # rax = scratch pointer into rowC
    movq %r13, %rdx                 # rdx = remaining j count

j_vec:
    cmpq $4, %rdx
    jl   j_tail
    vmovupd (%r11), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vmovupd (%rax), %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rax)
    addq $32, %rax
    addq $32, %r11
    subq $4, %rdx
    jmp  j_vec

j_tail:
    cmpq $0, %rdx
    je   j_done
    vmovsd (%r11), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5
    vmovsd (%rax), %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    vmovsd %xmm6, (%rax)
    addq $8, %rax
    addq $8, %r11
    decq %rdx
    jmp  j_tail

j_done:
    incq %r8
    jmp  k_loop

k_done:
    leaq (%r15, %r13, 8), %r15      # rowC += nj  (advance to next row of C)
    leaq (%rbx, %r14, 8), %rbx      # rowA += nk  (advance to next row of A)
    incq %rcx
    jmp  i_loop

i_done:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size gemm, .-gemm
