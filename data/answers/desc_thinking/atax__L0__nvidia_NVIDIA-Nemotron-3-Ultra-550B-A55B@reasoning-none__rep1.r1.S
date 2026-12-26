# atax.S
# Computes y = A^T * (A * x) using double precision AVX2
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)

.section .text
.align 16
.globl atax
.type atax, @function

atax:
    # Prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments (System V AMD64 ABI):
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    movq %rdi, %rbp       # m
    movq %rsi, %rbx       # n
    movq %rdx, %r12       # A
    movq %rcx, %r13       # x
    movq %r8,  %r14       # y
    movq %r9,  %r15       # tmp

    # ------------------------------------------------------------
    # Zero y[0..n-1] (vectorized)
    # ------------------------------------------------------------
    vxorpd %ymm0, %ymm0, %ymm0
    movq %rbx, %rcx       # rcx = n
    shrq $4, %rcx         # rcx = n / 4 (each ymm = 4 doubles)
    movq %r14, %rdi       # rdi = y
    testq %rcx, %rcx
    jz .Lzero_y_tail
.Lzero_y_vec:
    vmovapd %ymm0, (%rdi)
    addq $32, %rdi
    decq %rcx
    jnz .Lzero_y_vec
.Lzero_y_tail:
    movq %rbx, %rcx
    andq $3, %rcx         # remainder n % 4
    testq %rcx, %rcx
    jz .Lzero_y_done
.Lzero_y_scalar:
    vmovsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rcx
    jnz .Lzero_y_scalar
.Lzero_y_done:

    # ------------------------------------------------------------
    # Outer loop over rows i = 0 .. m-1
    # Use r10 for loop counter i
    # ------------------------------------------------------------
    xorq %r10, %r10       # i = 0
.Louter_i:
    cmpq %rbp, %r10
    jge .Louter_done

    # Compute row pointer: A + i * n * 8
    movq %r10, %rax
    imulq %rbx, %rax      # rax = i * n
    leaq (%r12,%rax,8), %rsi  # rsi = A + i*n*8 (row start)

    # tmp[i] = 0; compute dot = A[i,:] * x[:]
    vxorpd %ymm1, %ymm1, %ymm1   # accumulator for dot product (ymm1)
    movq %rbx, %rcx       # n
    shrq $4, %rcx         # n/4
    movq %r13, %rdi       # rdi = x
    testq %rcx, %rcx
    jz .Ldot_tail
.Ldot_vec:
    vmovapd (%rsi), %ymm2
    vmulpd (%rdi), %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    addq $32, %rsi
    addq $32, %rdi
    decq %rcx
    jnz .Ldot_vec
.Ldot_tail:
    movq %rbx, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    jz .Ldot_hadd
.Ldot_scalar:
    vmovsd (%rsi), %xmm2
    vmulsd (%rdi), %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .Ldot_scalar

.Ldot_hadd:
    # Horizontal sum of ymm1 (4 doubles) -> xmm1[0]
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    # Store tmp[i] = dot
    vmovsd %xmm1, (%r15,%r10,8)   # tmp[i] = dot

    # --------------------------------------------------------
    # y += A[i,:] * tmp[i]  (broadcast tmp[i] to ymm, multiply row, add to y)
    # --------------------------------------------------------
    vbroadcastsd (%r15,%r10,8), %ymm3   # ymm3 = [tmp[i], tmp[i], tmp[i], tmp[i]]

    # Recompute row pointer (rax still holds i*n)
    leaq (%r12,%rax,8), %rsi  # rsi = A + i*n*8
    movq %r14, %rdi           # rdi = y
    movq %rbx, %rcx
    shrq $4, %rcx
    testq %rcx, %rcx
    jz .Ly_tail
.Ly_vec:
    vmovapd (%rsi), %ymm2
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd (%rdi), %ymm2, %ymm4
    vmovapd %ymm4, (%rdi)
    addq $32, %rsi
    addq $32, %rdi
    decq %rcx
    jnz .Ly_vec
.Ly_tail:
    movq %rbx, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    jz .Lnext_i
.Ly_scalar:
    vmovsd (%rsi), %xmm2
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd (%rdi), %xmm2, %xmm2
    vmovsd %xmm2, (%rdi)
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .Ly_scalar

.Lnext_i:
    incq %r10
    jmp .Louter_i

.Louter_done:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size atax, .-atax
