.section .text
.globl mvt
.type mvt, @function
mvt:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers
    # ------------------------------------------------------------
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # ------------------------------------------------------------
    # Register assignment (System V AMD64 ABI)
    # On entry:
    #   %rdi = n
    #   %rsi = x1
    #   %rdx = x2
    #   %rcx = y_1
    #   %r8  = y_2
    #   %r9  = A
    #
    # Callee-saved (will be restored):
    #   %r12 = A_row_ptr (current row of A)
    #   %r13 = temporary pointer (y_1 ptr in 1st matmul, A ptr in 2nd)
    #   %r14 = end pointer for inner loops
    #
    # Caller-saved used freely:
    #   %r10 = n
    #   %r11 = n8 = n * 8 (row stride in bytes)
    #   %rax = outer loop counter (i then j)
    #   %rdi = inner loop pointer (A row in 1st, x2 in 2nd)
    #   %rsi, %rdx, %rcx, %r8, %r9 keep base pointers
    # ------------------------------------------------------------

    movq    %rdi, %r10          # %r10 = n
    movq    %r10, %r11
    salq    $3, %r11            # %r11 = n8 = n * 8
    movq    %r9, %r12           # %r12 = A_row_ptr = A
    xorq    %rax, %rax          # %rax = i = 0

.Louter1:                       # for (i = 0; i < n; i++)
    movq    %r12, %rdi          # %rdi = pointer into A row i
    movq    %rcx, %r13          # %r13 = pointer into y_1
    leaq    (%r12,%r11), %r14   # %r14 = A_row_end = A_row_ptr + n8
    vxorpd  %ymm0, %ymm0, %ymm0 # %ymm0 = 0 (vector accumulator)

.Lvec_loop1:                    # vectorised inner loop (step 4)
    vmovupd (%rdi), %ymm1       # load 4 doubles from A[i][j..j+3]
    vmovupd (%r13), %ymm2       # load 4 doubles from y_1[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm1 # multiply
    vaddpd  %ymm1, %ymm0, %ymm0 # accumulate
    addq    $32, %rdi           # advance A pointer by 32 bytes (4 doubles)
    addq    $32, %r13           # advance y_1 pointer
    cmpq    %r14, %rdi
    jl      .Lvec_loop1

    # Horizontal reduction of %ymm0 -> scalar in %xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0 # %xmm0[0] = sum of 4 elements

.Lscalar_loop1:                 # remainder loop (n % 4 elements)
    cmpq    %r14, %rdi
    jge     .Lstore_x1
    movsd   (%rdi), %xmm1       # load A[i][j]
    mulsd   (%r13), %xmm1       # multiply by y_1[j]
    addsd   %xmm1, %xmm0        # accumulate
    addq    $8, %rdi
    addq    $8, %r13
    jmp     .Lscalar_loop1

.Lstore_x1:                     # x1[i] += accumulated sum
    movsd   (%rsi,%rax,8), %xmm1# load original x1[i]
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi,%rax,8)# store updated x1[i]

    # advance to next row
    addq    %r11, %r12          # A_row_ptr += n8
    incq    %rax                # i++
    cmpq    %r10, %rax
    jl      .Louter1

    # ------------------------------------------------------------
    # Second multiplication: x2 += A^T * y_2
    # Transformed to: for j in 0..n-1: x2[i] += A[j][i] * y_2[j]
    # Outer loop over j, inner loop over i (contiguous access on A row j and x2)
    # ------------------------------------------------------------
    movq    %r9, %r12           # reset A_row_ptr = A
    leaq    (%rdx,%r11), %r14   # %r14 = x2_end = x2 + n8
    xorq    %rax, %rax          # %rax = j = 0

.Louter2:                       # for (j = 0; j < n; j++)
    # broadcast y_2[j] to all lanes of %ymm0
    movsd   (%r8,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq    %rdx, %rdi          # %rdi = pointer into x2 (start of x2)
    movq    %r12, %r13          # %r13 = pointer into A row j

.Lvec_loop2:                    # vectorised inner loop over i (step 4)
    vmovupd (%rdi), %ymm1       # load x2[i..i+3]
    vmovupd (%r13), %ymm2       # load A[j][i..i+3]
    vmulpd  %ymm0, %ymm2, %ymm2 # multiply by broadcast y_2[j]
    vaddpd  %ymm2, %ymm1, %ymm1 # accumulate
    vmovupd %ymm1, (%rdi)       # store back to x2
    addq    $32, %rdi
    addq    $32, %r13
    cmpq    %r14, %rdi
    jl      .Lvec_loop2

.Lscalar_loop2:                 # remainder loop (n % 4 elements)
    cmpq    %r14, %rdi
    jge     .Lnext_j
    movsd   (%rdi), %xmm1       # load x2[i]
    movsd   (%r13), %xmm2       # load A[j][i]
    mulsd   %xmm0, %xmm2        # multiply by y_2[j] (low 64 bits of %xmm0)
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%rdi)       # store updated x2[i]
    addq    $8, %rdi
    addq    $8, %r13
    jmp     .Lscalar_loop2

.Lnext_j:
    addq    %r11, %r12          # A_row_ptr += n8 (next row of A)
    incq    %rax                # j++
    cmpq    %r10, %rax
    jl      .Louter2

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size mvt, .-mvt
