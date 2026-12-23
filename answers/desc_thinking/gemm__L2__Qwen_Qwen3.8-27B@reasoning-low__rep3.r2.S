	.globl gemm
	.type gemm, @function
	.size gemm, . - gemm

	.text

gemm:
    # Arguments (System V AMD64 ABI):
    # %rdi = ni, %rsi = nj, %rdx = nk
    # %xmm0 = alpha, %xmm1 = beta
    # %rcx = C, %r8 = A, %r9 = B

    # Save arguments to callee-saved registers
    movq   %rdi, %r12        # ni
    movq   %rsi, %r13        # nj
    movq   %rdx, %r14        # nk
    movq   %rcx, %r15        # C
    movq   %r8,  %rbx        # A
    movq   %r9,  %rbp        # B
    movapd %xmm0, %xmm15     # alpha
    movapd %xmm1, %xmm14     # beta

    # Save callee-saved registers we will clobber
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r10
    pushq %r11

    # i = 0
    xorq %rdi, %rdi
.Li_loop:
    cmpq %r12, %rdi
    jge  .Ldone

    # j = 0
    xorq %rsi, %rsi
.Lj_loop:
    cmpq %r13, %rsi
    jge  .Lnext_i

    # r10 = &A[i * nk]  (start of row i of A)
    movq  %rdi, %rax
    imulq %r14, %rax
    leaq  (%rbx, %rax, 8), %r10

    # r11 = &B[j]  (top of column j of B)
    leaq  (%rbp, %rsi, 8), %r11

    # Decide: 2-wide SIMD or scalar tail?
    movq  %r13, %rax
    subq  %rsi, %rax
    cmpq  $2, %rax
    jl    .Lscalar_j

    # ===== 2-wide SIMD inner loop =====
    xorpd %xmm2, %xmm2            # acc = [0, 0]
    xorq  %rdx, %rdx              # k = 0
.Lk_loop_simd:
    movsd    (%r10), %xmm3        # xmm3 = A[i*nk + k]
    unpcklpd %xmm3, %xmm3         # xmm3 = [a, a]
    movupd   (%r11), %xmm4        # xmm4 = [B[k*nj+j], B[k*nj+j+1]]
    mulpd    %xmm4, %xmm3         # xmm3 = a * [b0, b1]
    addpd    %xmm3, %xmm2         # acc += a * [b0, b1]
    addq     $8, %r10             # A ptr += 1 element
    leaq     (%r11, %r13, 8), %r11  # B ptr += nj elements
    incq     %rdx
    cmpq     %r14, %rdx
    jne      .Lk_loop_simd

    # C[i*nj + j..j+1] = alpha * acc + beta * C[i*nj + j..j+1]
    movq   %rdi, %rax
    imulq  %r13, %rax
    leaq   (%r15, %rax, 8), %rax
    leaq   (%rax, %rsi, 8), %rax
    movupd (%rax), %xmm5
    mulpd  %xmm14, %xmm5         # beta * C
    mulpd  %xmm15, %xmm2         # alpha * acc
    addpd  %xmm5, %xmm2
    movupd %xmm2, (%rax)
    jmp    .Lnext_j

    # ===== Scalar inner loop (1 column) =====
.Lscalar_j:
    xorpd  %xmm2, %xmm2          # acc = 0
    xorq   %rdx, %rdx            # k = 0
.Lk_loop_scalar:
    movsd  (%r10), %xmm3         # A[i*nk + k]
    movsd  (%r11), %xmm4         # B[k*nj + j]
    mulsd  %xmm4, %xmm3          # a * b
    addsd  %xmm3, %xmm2          # acc += a * b
    addq   $8, %r10
    leaq   (%r11, %r13, 8), %r11
    incq   %rdx
    cmpq   %r14, %rdx
    jne    .Lk_loop_scalar

    # C[i*nj + j] = alpha * acc + beta * C[i*nj + j]
    movq   %rdi, %rax
    imulq  %r13, %rax
    leaq   (%r15, %rax, 8), %rax
    leaq   (%rax, %rsi, 8), %rax
    movsd  (%rax), %xmm5
    mulsd  %xmm14, %xmm5         # beta * C
    mulsd  %xmm15, %xmm2         # alpha * acc
    addsd  %xmm5, %xmm2
    movsd  %xmm2, (%rax)
    jmp    .Lnext_j

.Lnext_j:
    addq   $2, %rsi
    jmp    .Lj_loop

.Lnext_i:
    incq   %rdi
    jmp    .Li_loop

.Ldone:
    popq %r11
    popq %r10
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
