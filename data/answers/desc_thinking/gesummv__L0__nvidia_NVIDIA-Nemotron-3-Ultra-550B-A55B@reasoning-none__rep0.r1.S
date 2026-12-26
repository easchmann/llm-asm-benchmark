#include <linux/unistd.h>
#include <asm/unistd_64.h>

.text
.globl gesummv
.type gesummv, @function

# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
gesummv:
    # Prologue: save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Argument mapping (System V AMD64 ABI):
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    movq %rdi, %rbx          # rbx = n (constant, callee-saved)
    movq %rsi, %r12          # r12 = A base pointer
    movq %rdx, %r13          # r13 = B base pointer
    movq %rcx, %r14          # r14 = tmp base pointer
    movq %r8, %r15           # r15 = x base pointer
    # r9 = y base pointer (volatile, but we keep it in r9)

    # Broadcast alpha and beta to XMM registers for scalar scaling
    # xmm3 = alpha, xmm4 = beta
    vmovsd %xmm0, %xmm3
    vmovsd %xmm1, %xmm4

    # Outer loop index i in r10 (volatile, ok since no function calls)
    xorq %r10, %r10          # i = 0

    testq %rbx, %rbx
    jle .L_outer_end         # if n <= 0, skip (n >= 1 per spec)

.L_outer_loop:
    # Initialize accumulators for this row
    vxorpd %xmm0, %xmm0, %xmm0    # sumA (tmp[i] accumulator)
    vxorpd %xmm1, %xmm1, %xmm1    # sumB (y[i]   accumulator)

    # Current row pointers
    leaq (%r12, %r10, 8), %rsi    # rsi = &A[i*n]  (r10=i, but need i*n. Use lea with scale? No, scale is 1,2,4,8. n is variable.)
    # Correct pointer arithmetic: row_i = base + i * n * 8
    # Since n is in rbx, we need multiply. Use r11 for scratch.
    imulq %rbx, %r10, %r11        # r11 = i * n
    leaq (%r12, %r11, 8), %rsi    # rsi = A + i*n*8
    leaq (%r13, %r11, 8), %rdi    # rdi = B + i*n*8
    movq %r15, %r8                # r8 = x (reset for each row)

    # Inner loop counter
    movq %rbx, %rcx               # rcx = n

    # Main vectorized inner loop (process 4 doubles per iteration)
    # Check if n >= 4
    cmpq $4, %rcx
    jl .L_scalar_inner            # if n < 4, jump to scalar cleanup

    # Vector loop counter: n / 4
    movq %rcx, %rax
    shrq $2, %rax                 # rax = n / 4
    testq %rax, %rax
    jz .L_scalar_inner

.L_vector_inner:
    # Load 4 elements from x (unaligned)
    vmovupd (%r8), %ymm5
    addq $32, %r8

    # Load 4 elements from A row
    vmovupd (%rsi), %ymm6
    addq $32, %rsi

    # Load 4 elements from B row
    vmovupd (%rdi), %ymm7
    addq $32, %rdi

    # FMA: sumA += A * x; sumB += B * x
    # vfmadd231pd ymm0, ymm5, ymm6  -> ymm0 = ymm5 * ymm6 + ymm0
    vfmadd231pd %ymm5, %ymm6, %ymm0
    vfmadd231pd %ymm5, %ymm7, %ymm1

    decq %rax
    jnz .L_vector_inner

.L_scalar_inner:
    # Handle remaining 0-3 elements
    andq $3, %rcx                 # rcx = n % 4
    jz .L_inner_done

.L_scalar_loop:
    vmovsd (%r8), %xmm5           # load x[j]
    vmovsd (%rsi), %xmm6          # load A[i][j]
    vmovsd (%rdi), %xmm7          # load B[i][j]

    vfmadd231sd %xmm5, %xmm6, %xmm0   # sumA += A*x
    vfmadd231sd %xmm5, %xmm7, %xmm1   # sumB += B*x

    addq $8, %r8
    addq $8, %rsi
    addq $8, %rdi
    decq %rcx
    jnz .L_scalar_loop

.L_inner_done:
    # Horizontal sum of sumA (ymm0) and sumB (ymm1)
    # ymm0 = [a0, a1, a2, a3]
    vextractf128 $1, %ymm0, %xmm2     # xmm2 = [a2, a3]
    vaddpd %xmm2, %xmm0, %xmm0        # xmm0 = [a0+a2, a1+a3]
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0 = [a0+a2+a1+a3, a0+a2+a1+a3]
    # sumA is now in xmm0[0]

    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    # sumB is now in xmm1[0]

    # Store tmp[i] = sumA
    vmovsd %xmm0, (%r14)

    # y[i] = alpha * sumA + beta * sumB
    vmulsd %xmm3, %xmm0, %xmm0        # alpha * sumA
    vmulsd %xmm4, %xmm1, %xmm1        # beta  * sumB
    vaddsd %xmm1, %xmm0, %xmm0        # xmm0 = y[i]
    vmovsd %xmm0, (%r9)

    # Advance output pointers
    addq $8, %r14                     # tmp++
    addq $8, %r9                      # y++

    # Next row
    incq %r10                         # i++
    cmpq %rbx, %r10
    jl .L_outer_loop

.L_outer_end:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gesummv, .-gesummv
