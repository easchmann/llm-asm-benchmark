.text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r14         # tsteps
    movq %rsi, %r15         # n
    movq %rdx, %r12         # A
    movq %rcx, %r13         # B

    # n_float = n * 8 (bytes per row)
    movq %rsi, %rax
    shlq $3, %rax
    movq %rax, %r8          # r8 = n_float

    # Broadcast 0.2 to xmm0 (for 128-bit operations)
    vmovsd .LC0(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vextractf128 $0, %ymm0, %xmm0   # xmm0 = {0.2, 0.2}

    # If tsteps is odd, swap A and B so that after even number of steps we end in original arrays.
    testb $1, %r14b
    jz .L_even_tsteps
    movq %r12, %rax
    movq %r13, %r12
    movq %rax, %r13
.L_even_tsteps:

    # Each iteration of outer loop does two Jacobi steps: src->dst, then dst->src.
    shrq $1, %r14           # r14 = tsteps / 2
    testq %r14, %r14
    jz .L_done

    # r12 = current read pointer (src), r13 = current write pointer (dst)
.L_outer_loop:
    # Loop over interior rows i = 1 .. n-2
    movq $1, %rax           # i = 1
    leaq -1(%r15), %rbx     # rbx = n-1 (exclusive upper bound)

.L_i_loop:
    cmpq %rbx, %rax
    jge .L_i_done

    # byte offset of row i: i * n_float
    movq %rax, %rcx
    imulq %r8, %rcx         # rcx = i * n_float

    # Precompute row base offsets for i-1, i, i+1
    leaq (%rcx,%r8), %r9    # r9 = (i+1) * n_float
    leaq (%rcx,%r8), %r10
    subq %r8, %r10          # r10 = (i-1) * n_float

    # Loop over interior columns j = 1 .. n-2, step 2 (process 2 doubles per iter)
    movq $1, %rdx           # j = 1
    leaq -1(%r15), %r11     # r11 = n-1 (exclusive upper bound for j)

.L_j_loop:
    cmpq %r11, %rdx
    jge .L_j_done

    # byte offset of column j-1: (j-1)*8 = j*8 - 8
    leaq (%rdx,%rdx,4), %rbp  # rbp = j * 8
    subq $8, %rbp             # rbp = (j-1) * 8

    # Load 2 doubles from row i-1 at columns j-1, j
    vmovupd (%r12,%r10,%rbp), %xmm1
    # Load 2 doubles from row i-1 at columns j+1, j+2
    vmovupd 16(%r12,%r10,%rbp), %xmm2

    # Load 2 doubles from row i at columns j-1, j
    vmovupd (%r12,%rcx,%rbp), %xmm3
    # Load 2 doubles from row i at columns j+1, j+2
    vmovupd 16(%r12,%rcx,%rbp), %xmm4

    # Load 2 doubles from row i+1 at columns j-1, j
    vmovupd (%r12,%r9,%rbp), %xmm5
    # Load 2 doubles from row i+1 at columns j+1, j+2
    vmovupd 16(%r12,%r9,%rbp), %xmm6

    # Now compute for two columns j and j+1.
    # xmm1 = [src[i-1][j-1], src[i-1][j]]
    # xmm2 = [src[i-1][j+1], src[i-1][j+2]]
    # xmm3 = [src[i][j-1], src[i][j]]
    # xmm4 = [src[i][j+1], src[i][j+2]]
    # xmm5 = [src[i+1][j-1], src[i+1][j]]
    # xmm6 = [src[i+1][j+1], src[i+1][j+2]]

    # For output j: center = xmm3[1] (src[i][j]), left = xmm3[0], right = xmm4[0], up = xmm1[1], down = xmm5[1]
    # For output j+1: center = xmm4[0], left = xmm3[1], right = xmm4[1], up = xmm2[0], down = xmm6[0]

    # Construct vectors for the two outputs:
    # centers = [xmm3[1], xmm4[0]]
    vshufpd $0b10, %xmm3, %xmm4, %xmm7   # xmm7 = centers
    # lefts = [xmm3[0], xmm3[1]]
    vshufpd $0b00, %xmm3, %xmm3, %xmm8   # xmm8 = lefts
    # rights = [xmm4[0], xmm4[1]]
    vmovapd %xmm4, %xmm9                 # xmm9 = rights
    # ups = [xmm1[1], xmm2[0]]
    vshufpd $0b10, %xmm1, %xmm2, %xmm10  # xmm10 = ups
    # downs = [xmm5[1], xmm6[0]]
    vshufpd $0b10, %xmm5, %xmm6, %xmm11  # xmm11 = downs

    # Sum = centers + lefts + rights + ups + downs
    vaddpd %xmm8, %xmm7, %xmm7
    vaddpd %xmm9, %xmm7, %xmm7
    vaddpd %xmm10, %xmm7, %xmm7
    vaddpd %xmm11, %xmm7, %xmm7

    # Multiply by 0.2
    vmulpd %xmm0, %xmm7, %xmm7

    # Store to dst (r13) at row i, columns j, j+1: byte offset = i*n_float + j*8
    leaq (%rcx,%rdx,8), %rbp
    vmovupd %xmm7, (%r13,%rbp)

    # Next j += 2
    addq $2, %rdx
    jmp .L_j_loop

.L_j_done:
    incq %rax
    jmp .L_i_loop

.L_i_done:
    # Swap src and dst for next iteration
    movq %r12, %rax
    movq %r13, %r12
    movq %rax, %r13

    decq %r14
    jnz .L_outer_loop

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.LC0:
    .double 0.2
