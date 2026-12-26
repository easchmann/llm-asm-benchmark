    .text
    .globl trmm
trmm:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12

    # Broadcast alpha to ymm0
    vbroadcastsd %xmm0, %ymm0

    # r12 = n & -4 (number of full vector elements)
    movq %rsi, %r12
    andq $-4, %r12

    # r9 = i = 0
    xorq %r9, %r9

.Lrow_loop:
    cmpq %rdi, %r9
    jge .Ldone

    # Compute destination row pointer: r8 = B + 8*n*i
    leaq (%rcx,%r9,8), %r8
    imulq %rsi, %r9
    leaq (%rcx,%r9,8), %r8
    # (restore r9 to original i for next iterations)
    xorl %r9d, %r9d
    addq %rdi, %r9
    subq %rdi, %r9
    movq %r9, %r10            # save i temporarily
    # We'll manage r9 differently: keep original i in r9
    # Recompute r8 correctly
    movq %r10, %r9            # restore i
    movq %r9, %r10            # save i in r10
    imulq %rsi, %r10          # r10 = i * n
    leaq (%rcx,%r10,8), %r8   # r8 = B + i*n*8
    # r10 is now free

    # k = i+1
    leaq 1(%r9), %r11         # r11 = k = i + 1

.Lk_loop:
    cmpq %rdi, %r11
    jge .Lscale_row

    # Compute A[k][i] address: A + 8*(k*m + i)
    # rax = A + k*m*8 + i*8
    movq %rdx, %rax
    imulq %rdi, %r11          # r11 = k * m
    addq %r9, %r11            # r11 = k*m + i
    leaq (%rdx,%r11,8), %rax  # rax = &A[k][i]
    movq %r11, %r10           # (temporarily store index)
    # r10 is free for column index j now

    # Load A[k][i] and broadcast
    vbroadcastsd (%rax), %ymm2

    # Restore r11 = original k (we clobbered it)
    movq %r11, %r10
    subq %r9, %r10            # r10 = original k - i
    addq %r9, %r10            # r10 = k
    movq %r10, %r11

    # Compute B[k][j] address: r10 = B + 8*(k*n + j)
    # We'll need to index row k
    movq %rsi, %r10
    imulq %r11, %r10          # r10 = k * n
    leaq (%rcx,%r10,8), %r10  # r10 = &B[k][0]

    # Column loop: j = 0, vectorized
    xorl %ebx, %ebx           # j = 0

    cmpq %r12, %rbx
    jge .Lscalar_tail

.Lvector_loop:
    # Load B[i][j..j+3] into ymm3
    vmovupd (%r8,%rbx,8), %ymm3
    # Load B[k][j..j+3] into ymm4
    vmovupd (%r10,%rbx,8), %ymm4
    # Multiply: ymm4 * A_k_i
    vmulpd %ymm2, %ymm4, %ymm4
    # Add to B[i]
    vaddpd %ymm4, %ymm3, %ymm3
    # Store back
    vmovupd %ymm3, (%r8,%rbx,8)
    # j += 4
    addq $4, %rbx
    cmpq %r12, %rbx
    jl .Lvector_loop

.Lscalar_tail:
    cmpq %rsi, %rbx
    jge .Lnext_k

.Lscalar_loop:
    # Load B[i][j] scalar
    movsd (%r8,%rbx,8), %xmm3
    # Load B[k][j] scalar
    movsd (%r10,%rbx,8), %xmm4
    # Multiply by A[k][i]
    vmulsd %xmm2, %xmm4, %xmm4
    # Add
    vaddsd %xmm4, %xmm3, %xmm3
    # Store
    movsd %xmm3, (%r8,%rbx,8)
    incq %rbx
    cmpq %rsi, %rbx
    jl .Lscalar_loop

.Lnext_k:
    incq %r11              # k++
    jmp .Lk_loop

.Lscale_row:
    # Scale row i by alpha
    # Vector part
    xorl %ebx, %ebx
    cmpq %r12, %rbx
    jge .Lscale_scalar

.Lscale_vector:
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq $4, %rbx
    cmpq %r12, %rbx
    jl .Lscale_vector

.Lscale_scalar:
    cmpq %rsi, %rbx
    jge .Lnext_row
.Lscale_scalar_loop:
    movsd (%r8,%rbx,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    movsd %xmm3, (%r8,%rbx,8)
    incq %rbx
    cmpq %rsi, %rbx
    jl .Lscale_scalar_loop

.Lnext_row:
    incq %r9                # i++
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r12
    popq %rbx
    ret
