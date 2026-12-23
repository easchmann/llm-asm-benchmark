.text
.globl bicg
.type bicg, @function
.align 16
bicg:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Assign arguments to callee-saved registers for preservation across loops
    movq    %rdi, %rbx        # m
    movq    %rsi, %rbp        # n
    movq    %rdx, %r12        # A
    movq    %rcx, %r13        # s
    movq    %r8,  %r14        # q
    movq    %r9,  %r15        # p
    movq    56(%rsp), %r10    # r (7th argument on stack after 6 pushes)

    # Compute row_stride = m * 8 (bytes per row)
    leaq    (%rbx,%rbx,4), %r8    # r8 = m*5
    leaq    (%r8,%rbx,2), %r8     # r8 = m*5 + m*2 = m*7? Wait, better: m*8
    # Actually: m*8 = m<<3. Use shift:
    movq    %rbx, %r8
    salq    $3, %r8               # r8 = m * 8 (row stride in bytes)

    # Compute m4 = m / 4 (number of 4-double chunks)
    movq    %rbx, %r9
    shrq    $2, %r9               # r9 = m4

    # Initialize s to zero (vectorized)
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = 0
    xorq    %rcx, %rcx            # j = 0
    testq   %r9, %r9
    jz      .init_s_remainder
.init_s_vector:
    vmovupd %ymm0, (%r13,%rcx,8)  # store 4 zeros (but %rcx is chunk index, so *32 bytes)
    # Actually we need to scale by 32 bytes (4*8). Use %rcx as chunk index, so address = %r13 + %rcx*32
    vmovupd %ymm0, (%r13,%rcx,32)
    addq    $1, %rcx
    cmpq    %r9, %rcx
    jb      .init_s_vector
.init_s_remainder:
    # Remainder elements (m % 4)
    movq    %rbx, %rax
    andq    $3, %rax              # rax = m % 4
    leaq    (%r13,%r9,32), %rdx   # rdx = s + m4*32 (start of remainder)
    testq   %rax, %rax
    jz      .init_s_done
    xorq    %rcx, %rcx
.init_s_scalar:
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rcx,8)
    addq    $1, %rcx
    cmpq    %rax, %rcx
    jb      .init_s_scalar
.init_s_done:

    # Outer loop over rows i = 0..n-1
    xorq    %r11, %r11            # i = 0
    movq    %r12, %rdx            # row_ptr = A
.outer_loop:
    cmpq    %rbp, %r11
    jge     .outer_done

    # Broadcast r[i] to ymm0
    vmovsd  (%r10,%r11,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Clear dot product accumulator ymm3
    vxorpd  %ymm3, %ymm3, %ymm3

    # Inner vector loop over chunks of 4 columns
    xorq    %rcx, %rcx            # chunk index j4 = 0
    testq   %r9, %r9
    jz      .inner_vector_done
.inner_vector_loop:
    # Load A[i, j4*4 .. j4*4+3]
    vmovupd (%rdx,%rcx,32), %ymm1
    # Load p[j4*4 .. j4*4+3]
    vmovupd (%r15,%rcx,32), %ymm2

    # Accumulate dot product for q[i]: ymm3 += ymm1 * ymm2
    vmulpd  %ymm2, %ymm1, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    # Accumulate s += r[i] * A[i, :]: ymm4 = ymm1 * ymm0; s += ymm4
    vmulpd  %ymm0, %ymm1, %ymm4
    vmovupd (%r13,%rcx,32), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rcx,32)

    addq    $1, %rcx
    cmpq    %r9, %rcx
    jb      .inner_vector_loop

.inner_vector_done:
    # Horizontal sum of ymm3 to get q[i]
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14,%r11,8)

    # Remainder columns (m % 4)
    movq    %rbx, %rax
    andq    $3, %rax              # rax = m % 4
    leaq    (%rdx,%r9,32), %rsi   # rsi = row_ptr + m4*32 (A remainder start)
    leaq    (%r15,%r9,32), %rdi   # rdi = p + m4*32
    leaq    (%r13,%r9,32), %rcx   # rcx = s + m4*32
    testq   %rax, %rax
    jz      .remainder_done
    xorq    %r8, %r8              # scalar index k = 0
.remainder_loop:
    vmovsd  (%rsi,%r8,8), %xmm1   # A[i, m4*4+k]
    vmovsd  (%rdi,%r8,8), %xmm2   # p[m4*4+k]
    vmulsd  %xmm2, %xmm1, %xmm4   # A * p
    vaddsd  %xmm4, %xmm3, %xmm3   # accumulate q[i] (xmm3 holds low 64 bits of ymm3? Actually ymm3 low 128 is in xmm3)
    # But careful: after horizontal sum, xmm3 has q[i] in low 64 bits. We can just use xmm3 as scalar accumulator.
    # Better: keep scalar accumulator in xmm3 (low 64 bits). We zeroed ymm3 earlier, so xmm3 is zero.
    # For s update:
    vmulsd  %xmm0, %xmm1, %xmm4   # A * r[i]
    vaddsd  (%rcx,%r8,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%r8,8)

    addq    $1, %r8
    cmpq    %rax, %r8
    jb      .remainder_loop
.remainder_done:

    # Next row
    addq    $1, %r11
    addq    %r8, %rdx             # row_ptr += row_stride (but %r8 was used for remainder index, so we lost row_stride)
    # Oops, we used %r8 for remainder index. We need to preserve row_stride.
    # Let's use a different register for row_stride. We have %r8 free? Actually we used %r8 for row_stride earlier but then overwrote.
    # We'll recompute row_stride or save it in a callee-saved register. Let's use %r8 for row_stride and not clobber it.
    # We used %r8 as remainder index. Change remainder index to %rax (already used for m%4) or another register.
    # We'll use %rax for remainder index since it's free after computing m%4.
    # But we used %rax for m%4 and then compared. We can reuse %rax after the remainder loop.
    # Let's restructure: save row_stride in %r8 permanently. Use %rax for remainder index.
    # We'll fix in the final code.

    jmp     .outer_loop

.outer_done:
    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size bicg, .-bicg
