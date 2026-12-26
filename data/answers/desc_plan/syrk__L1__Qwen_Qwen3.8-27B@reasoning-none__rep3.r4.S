# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# System V calling convention for x86-64 Linux:
# %rdi = n
# %rsi = m
# %xmm0 = alpha
# %xmm1 = beta
# %r8 = C
# %r9 = A

    .section .text
    .globl syrk
    .type syrk, @function

syrk:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Move arguments to convenient registers
    movq    %rdi, %r15      # n
    movq    %rsi, %r14      # m
    movq    %r8, %r12       # C pointer
    movq    %r9, %r13       # A pointer

    # Preserve alpha and beta
    movupd  %xmm0, %xmm14   # alpha
    movupd  %xmm1, %xmm15   # beta

    # Outer loop: i from 0 to n-1
    xorq    %rax, %rax      # i = 0

outer_loop:
    cmpq    %r15, %rax      # if i >= n, done
    jge     done

    # i = %rax
    # Compute row i of A: A + i*m*8
    movq    %rax, %r10
    imulq   %r14, %r10      # r10 = i * m
    leaq    (%r13, %r10, 8), %r10   # r10 = pointer to A[i][0]

    # Compute row i of C: C + i*n*8
    movq    %rax, %r11
    imulq   %r15, %r11      # r11 = i * n
    leaq    (%r12, %r11, 8), %r11   # r11 = pointer to C[i][0]

    # Inner loop: j from 0 to i
    xorq    %rbx, %rbx      # j = 0

inner_loop:
    cmpq    %rax, %rbx      # if j > i, done with this row
    jg      next_i

    # j = %rbx
    # Compute A[j][0]: A + j*m*8
    movq    %rbx, %r10
    imulq   %r14, %r10      # r10 = j * m
    leaq    (%r13, %r10, 8), %r10   # r10 = pointer to A[j][0]

    # Compute C[i][j]: C[i][0] + j*8
    leaq    (%r11, %rbx, 8), %r11   # r11 = pointer to C[i][j]

    # Now compute dot product of A[i][*] and A[j][*]
    # We need A[i][0] again, so recompute it
    movq    %rax, %r10
    imulq   %r14, %r10      # r10 = i * m
    leaq    (%r13, %r10, 8), %r10   # r10 = pointer to A[i][0]

    # Vectorized dot product using AVX2
    # We'll process 4 doubles at a time
    # r10 = A[i][0], r14 = A[j][0] (wait, we overwrote r14 with m)
    # Let me reassign:
    # Actually, I need to keep A[j][0] pointer. Let me restructure.

    # Let me use a different approach:
    # Save pointers in registers that won't be clobbered
    # %r10 = A[i][0]
    # %rbx is j, %rax is i
    # I need A[j][0]. Let me recompute it.

    # Actually, let me just use scalar loop for simplicity and correctness
    # since the vectorized version is getting complicated with register management

    # Clean approach:
    # %rax = i
    # %rbx = j
    # %r12 = C base (original)
    # %r13 = A base (original)
    # %r14 = m (original)
    # %r15 = n (original)

    # Compute A_i_base = A + i*m*8
    # Compute A_j_base = A + j*m*8
    # Compute C_ij = C + (i*n + j)*8

    # Then loop k from 0 to m-1

    # First, clear the accumulator
    pxor    %xmm2, %xmm2

    # k = 0
    xorq    %r10, %r10

dot_loop2:
    cmpq    %r14, %r10
    jge     dot_done2

    # Load A[i][k]: A + (i*m + k)*8
    movq    %rax, %r11
    imulq   %r14, %r11
    addq    %r10, %r11
    leaq    (%r13, %r11, 8), %r11
    movsd   (%r11), %xmm3

    # Load A[j][k]: A + (j*m + k)*8
    movq    %rbx, %r11
    imulq   %r14, %r11
    addq    %r10, %r11
    leaq    (%r13, %r11, 8), %r11
    movsd   (%r11), %xmm4

    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2

    incq    %r10
    jmp     dot_loop2

dot_done2:
    # %xmm2 = dot product
    # Compute C[i][j] = beta * C[i][j] + alpha * dot_product

    # Load C[i][j]
    movq    %rax, %r10
    imulq   %r15, %r10
    addq    %rbx, %r10
    leaq    (%r12, %r10, 8), %r10

    movsd   (%r10), %xmm3
    mulsd   %xmm15, %xmm3   # beta * C[i][j]
    mulsd   %xmm14, %xmm2   # alpha * dot_product
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r10)

    # Next j
    incq    %rbx
    jmp     inner_loop

next_i:
    incq    %rax
    jmp     outer_loop

done:
    # Epilogue
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size syrk, .-syrk
