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
    pushq   %r12   # Extra save (using %r12 for C pointer)

    # Move arguments to convenient registers
    movq    %rdi, %r15      # n
    movq    %rsi, %r14      # m
    movq    %r8, %r12       # C pointer
    movq    %r9, %r13       # A pointer
    # alpha in %xmm0, beta in %xmm1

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
    movq    %rax, %rbx
    imulq   %r14, %rbx      # rbx = i * m
    salq    $3, %rbx        # rbx = i * m * 8
    leaq    (%r13, %rbx), %r10   # r10 = pointer to A[i][0]

    # Compute row i of C: C + i*n*8
    movq    %rax, %rbx
    imulq   %r15, %rbx      # rbx = i * n
    salq    $3, %rbx        # rbx = i * n * 8
    leaq    (%r12, %rbx), %r11   # r11 = pointer to C[i][0]

    # Inner loop: j from 0 to i
    xorq    %rbx, %rbx      # j = 0

inner_loop:
    cmpq    %rax, %rbx      # if j > i, done with this row
    jg      next_i

    # j = %rbx
    # Compute A[j][0]: A + j*m*8
    movq    %rbx, %r10
    imulq   %r14, %r10      # r10 = j * m
    salq    $3, %r10        # r10 = j * m * 8
    leaq    (%r13, %r10), %r10   # r10 = pointer to A[j][0]

    # Compute C[i][j]: C[i][0] + j*8
    movq    %rbx, %r11
    salq    $3, %r11        # r11 = j * 8
    # But we need to add to the base of C[i][0]
    # Wait, I need to save the original C[i][0] pointer
    # Let me restructure: I'll use %r11 as the base for C[i][0]
    # and compute the offset separately

    # Actually, let me save C[i][0] to a different register
    # I'll use %r11 for A[j][0] and compute C[i][j] directly

    # Let me recompute:
    # A[i][0] is in the old value of %r10, but I just overwrote it
    # I need to be more careful with register allocation

    # Let me use:
    # %rax = i
    # %rbx = j
    # %r12 = C base
    # %r13 = A base
    # %r14 = m
    # %r15 = n
    # %xmm14 = alpha
    # %xmm15 = beta
    # For each (i,j):
    #   Compute A_i_ptr = A + i*m*8
    #   Compute A_j_ptr = A + j*m*8
    #   Compute C_ij_ptr = C + (i*n + j)*8
    #   Compute dot product of A[i][*] and A[j][*]
    #   Update C[i][j]

    # Let me redo this more carefully:

    # Save A[i][0] pointer - I need to compute it again
    movq    %rax, %r10
    imulq   %r14, %r10      # r10 = i * m
    salq    $3, %r10        # r10 = i * m * 8
    leaq    (%r13, %r10), %r10   # r10 = pointer to A[i][0]

    # A[j][0] pointer
    movq    %rbx, %r11
    imulq   %r14, %r11      # r11 = j * m
    salq    $3, %r11        # r11 = j * m * 8
    leaq    (%r13, %r11), %r11   # r11 = pointer to A[j][0]

    # C[i][j] pointer
    movq    %rax, %r10
    imulq   %r15, %r10      # r10 = i * n
    addq    %rbx, %r10      # r10 = i*n + j
    salq    $3, %r10        # r10 = (i*n + j) * 8
    leaq    (%r12, %r10), %r10   # r10 = pointer to C[i][j]

    # Now compute dot product of A[i][*] and A[j][*]
    # A_i_ptr = A[i][0], A_j_ptr = A[j][0]
    # But I just overwrote r10 with C[i][j] pointer!
    # I need to save A[i][0] pointer

    # Let me use different registers:
    # %r10 = A[i][0]
    # %r11 = A[j][0]
    # %r12 = C[i][j] (temporary)
    # But %r12 is C base...

    # This is getting complicated. Let me just compute addresses inline.

    # Dot product computation:
    # acc = 0
    # for k = 0 to m-1:
    #   acc += A[i*m + k] * A[j*m + k]

    # Use %xmm2 for accumulator
    pxor    %xmm2, %xmm2

    xorq    %r10, %r10      # k = 0

dot_loop:
    cmpq    %r14, %r10      # if k >= m, done
    jge     dot_done

    # A[i][k] is at A + (i*m + k) * 8
    movq    %rax, %r11
    imulq   %r14, %r11      # r11 = i * m
    addq    %r10, %r11      # r11 = i*m + k
    movsd   (%r13, %r11, 8), %xmm3   # A[i][k]

    # A[j][k] is at A + (j*m + k) * 8
    movq    %rbx, %r11
    imulq   %r14, %r11      # r11 = j * m
    addq    %r10, %r11      # r11 = j*m + k
    movsd   (%r13, %r11, 8), %xmm4   # A[j][k]

    mulsd   %xmm4, %xmm3   # xmm3 = A[i][k] * A[j][k]
    addsd   %xmm3, %xmm2   # acc += product

    incq    %r10
    jmp     dot_loop

dot_done:
    # %xmm2 = dot product
    # Compute C[i][j] = beta * C[i][j] + alpha * dot_product
    # C[i][j] is at C + (i*n + j) * 8

    movq    %rax, %r10
    imulq   %r15, %r10      # r10 = i * n
    addq    %rbx, %r10      # r10 = i*n + j
    leaq    (%r12, %r10, 8), %r10   # r10 = &C[i][j]

    movsd   (%r10), %xmm3   # load C[i][j]
    mulsd   %xmm15, %xmm3   # beta * C[i][j]
    mulsd   %xmm14, %xmm2   # alpha * dot_product
    addsd   %xmm2, %xmm3    # sum
    movsd   %xmm3, (%r10)   # store C[i][j]

    # Next j
    incq    %rbx
    jmp     inner_loop

next_i:
    incq    %rax
    jmp     outer_loop

done:
    # Epilogue
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %rbx
    ret

    .size syrk, .-syrk
