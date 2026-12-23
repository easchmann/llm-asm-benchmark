.text
.globl atax
.type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    movq %rdi, %r12      # m
    movq %rsi, %r13      # n
    movq %rdx, %r14      # A
    movq %rcx, %r15      # x
    movq %r8, %rbp       # y
    movq %r9, %rbx       # tmp

    # zero y[0..n-1]
    xorq %rax, %rax
    vxorpd %xmm0, %xmm0, %xmm0
.zero_y_loop:
    cmpq %r13, %rax
    jge .zero_y_done
    movsd %xmm0, (%rbp, %rax, 8)
    incq %rax
    jmp .zero_y_loop
.zero_y_done:

    xorq %r10, %r10      # i = 0
.outer_loop:
    cmpq %r12, %r10
    jge .outer_done

    # compute tmp[i] = sum_j A[i*n+j]*x[j]
    movq %r10, %rax
    imulq %r13, %rax     # i*n
    leaq (%r14, %rax, 8), %r8   # pointer to A[i*n]

    vxorpd %ymm1, %ymm1, %ymm1   # accumulator vector
    xorq %rcx, %rcx             # j = 0

    movq %r13, %r9
    andq $-4, %r9                # n rounded down to multiple of 4

.inner1_vec:
    cmpq %r9, %rcx
    jge .inner1_vec_done
    vmovupd (%r8, %rcx, 8), %ymm2
    vmovupd (%r15, %rcx, 8), %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm1
    addq $4, %rcx
    jmp .inner1_vec

.inner1_vec_done:
    vextractf128 $1, %ymm1, %xmm4
    vaddpd %xmm4, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1   # xmm1[0] = sum

.inner1_scalar:
    cmpq %r13, %rcx
    jge .inner1_done
    vmovsd (%r8, %rcx, 8), %xmm2
    vmovsd (%r15, %rcx, 8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rcx
    jmp .inner1_scalar

.inner1_done:
    vmovsd %xmm1, (%rbx, %r10, 8)   # tmp[i] = sum

    # y[j] += A[i*n+j] * tmp[i]  for j in 0..n-1
    vmovddup (%rbx, %r10, 8), %xmm5   # broadcast tmp[i] into xmm5 (lower 128)
    vinsertf128 $1, %xmm5, %ymm5, %ymm5  # broadcast to full ymm (dup of 2 doubles -> both lanes same value)

    xorq %rcx, %rcx
.inner2_vec:
    cmpq %r9, %rcx
    jge .inner2_vec_done
    vmovupd (%r8, %rcx, 8), %ymm2        # A[i*n+j..j+3]
    vmovupd (%rbp, %rcx, 8), %ymm3       # y[j..j+3]
    vfmadd231pd %ymm5, %ymm2, %ymm3
    vmovupd %ymm3, (%rbp, %rcx, 8)
    addq $4, %rcx
    jmp .inner2_vec

.inner2_vec_done:
    vmovsd (%rbx, %r10, 8), %xmm6   # scalar tmp[i] for remainder
.inner2_scalar:
    cmpq %r13, %rcx
    jge .inner2_done
    vmovsd (%r8, %rcx, 8), %xmm2
    vmulsd %xmm6, %xmm2, %xmm2
    vmovsd (%rbp, %rcx, 8), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rbp, %rcx, 8)
    incq %rcx
    jmp .inner2_scalar

.inner2_done:
    incq %r10
    jmp .outer_loop

.outer_done:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size atax, .-atax
