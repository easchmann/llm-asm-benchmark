#include <sys/asm.h>

.text
.global atax
.type atax, @function
.align 16

atax:
    # System V AMD64 ABI register usage:
    # RDI = m (long)
    # RSI = n (long)
    # RDX = A (const double*)
    # RCX = x (const double*)
    # R8  = y (double*)
    # R9  = tmp (double*)

    # Save callee-saved registers we will use
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14       # r14 = m
    movq %rsi, %r13       # r13 = n
    movq %rdx, %r12       # r12 = A
    movq %rcx, %rbp       # rbp = x
    movq %r8, %r15        # r15 = y
    # r9 = tmp

    # Clear y vector (n elements)
    testq %r13, %r13
    jle .L_y_cleared
    xorq %rax, %rax
    vxorpd %ymm0, %ymm0, %ymm0
.L_clear_y_vec:
    cmpq %r13, %rax
    jge .L_clear_y_scalar
    vmovupd %ymm0, (%r15,%rax,8)
    addq $4, %rax
    jmp .L_clear_y_vec
.L_clear_y_scalar:
    cmpq %r13, %rax
    jge .L_y_cleared
    vxorpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%r15,%rax,8)
    incq %rax
    jmp .L_clear_y_scalar

.L_y_cleared:

    # Compute tmp = A * x
    # tmp is m elements, A is m x n row-major
    testq %r14, %r14
    jle .L_atax_done

    xorq %rdi, %rdi       # row index i = 0
.L_row_loop:
    # Load row i of A: base = r12 + i * n * 8
    leaq (%r12,%rdi,8), %rbx
    imulq %r13, %rbx      # rbx = r12 + i * n * 8 (byte offset)
    # Actually, better: base = r12 + (i * n) * 8
    # Let's use rsi as n, but r13 holds n.
    # Compute offset = i * n * 8
    movq %rdi, %rax
    imulq %r13, %rax      # rax = i * n
    salq $3, %rax         # rax = i * n * 8 (bytes)
    addq %r12, %rax       # rax = &A[i*n]

    # Initialize dot product accumulator
    vxorpd %ymm1, %ymm1, %ymm1  # ymm1 = 4 partial sums
    vxorpd %ymm2, %ymm2, %ymm2  # ymm2 = 4 partial sums (unroll 2x)

    xorq %rcx, %rcx       # column index j = 0
    movq %r13, %rdx       # n
    shrq $1, %rdx         # n / 2 for 256-bit loads (2 doubles per ymm)
    jz .L_row_scalar_loop

.L_row_vec_loop:
    # Load 2 elements from x
    vmovupd (%rbp,%rcx,8), %ymm3      # x[j], x[j+1] -> low 128 bits
    # Load 2 elements from A row
    vmovupd (%rax,%rcx,8), %ymm4      # A[i,j], A[i,j+1]
    # Multiply
    vmulpd %ymm3, %ymm4, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1

    # Next 2 elements
    vmovupd 16(%rbp,%rcx,8), %ymm3
    vmovupd 16(%rax,%rcx,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2

    addq $4, %rcx
    decq %rdx
    jnz .L_row_vec_loop

    # Horizontal add ymm1 and ymm2
    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm3, %xmm1, %xmm1
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1       # sum in low 64 bits

    # Scalar remainder
    movq %r13, %rdx
    andq $3, %rdx       # remainder mod 4? Wait, we processed 4 per iter (2+2)
    # Actually loop processed 4 elements per iteration (two vmovupd of 2 each).
    # rcx is multiple of 4.
    # Remainder = n % 4
    movq %r13, %rdx
    andq $3, %rdx
    jz .L_row_store

.L_row_scalar_loop:
    vmovsd (%rbp,%rcx,8), %xmm3
    vmovsd (%rax,%rcx,8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1
    incq %rcx
    decq %rdx
    jnz .L_row_scalar_loop

.L_row_store:
    vmovsd %xmm1, (%r9,%rdi,8)    # tmp[i] = dot
    incq %rdi
    cmpq %r14, %rdi
    jl .L_row_loop

    # Now compute y = A^T * tmp
    # y is n elements. A^T is n x m. tmp is m elements.
    # For each column j of A (row j of A^T), compute dot product of column j with tmp.
    # Column j of A: A[i*n + j] for i=0..m-1. Stride n*8 bytes.
    # This is strided access. We can loop over i for each j, or transpose mentally.
    # Better: Loop over i (rows of A), and accumulate into y using tmp[i].
    # y[j] += A[i*n + j] * tmp[i]
    # This is a SAXPY-like operation per row.
    # We already zeroed y.

    xorq %rdi, %rdi       # i = 0
.L_accum_loop:
    # Load tmp[i]
    vmovsd (%r9,%rdi,8), %xmm0      # tmp[i]
    vbroadcastsd %xmm0, %ymm0       # broadcast to 4 lanes

    # Address of A[i,*]
    movq %rdi, %rax
    imulq %r13, %rax      # i * n
    salq $3, %rax         # *8
    addq %r12, %rax       # &A[i*n]

    xorq %rcx, %rcx       # j = 0
    movq %r13, %rdx
    shrq $2, %rdx         # n / 4
    jz .L_accum_scalar

.L_accum_vec_loop:
    vmovupd (%rax,%rcx,8), %ymm1      # A[i, j..j+3]
    vmulpd %ymm0, %ymm1, %ymm1        # * tmp[i]
    vaddpd (%r15,%rcx,8), %ymm1, %ymm1 # + y[j..j+3]
    vmovupd %ymm1, (%r15,%rcx,8)      # store y
    addq $4, %rcx
    decq %rdx
    jnz .L_accum_vec_loop

.L_accum_scalar:
    movq %r13, %rdx
    andq $3, %rdx
    jz .L_accum_next_row

.L_accum_scalar_loop:
    vmovsd (%rax,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vaddsd (%r15,%rcx,8), %xmm1, %xmm1
    vmovsd %xmm1, (%r15,%rcx,8)
    incq %rcx
    decq %rdx
    jnz .L_accum_scalar_loop

.L_accum_next_row:
    incq %rdi
    cmpq %r14, %rdi
    jl .L_accum_loop

.L_atax_done:
    # Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size atax, .-atax
