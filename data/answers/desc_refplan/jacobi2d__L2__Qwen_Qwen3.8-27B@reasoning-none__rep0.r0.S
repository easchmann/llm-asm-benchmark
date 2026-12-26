    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
    .align 8
Lconst_02:
    .long 0x3ECCCCCD, 0x3ECCCCCD, 0x3ECCCCCD, 0x3ECCCCCD

jacobi2d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # r8 = source pointer (A initially)
    # r9 = destination pointer (B initially)
    movq %rdx, %r8
    movq %rcx, %r9

    # rdi = 2 * tsteps (number of half-steps)
    shlq $1, %rdi

    # ymm15 = 0.2
    vmovddup $Lconst_02(%rip), %ymm15

    # Precompute:
    # n-2 in r14
    movq %rsi, %rax
    subq $2, %rax
    movq %rax, %r14

    # num_vec = (n-2) / 4 in r15
    shrq $2, %rax
    movq %rax, %r15

    # 8*n in rbx
    movq %rsi, %rax
    shlq $3, %rax
    movq %rax, %rbx

    # Half-step loop
    # rdi = remaining half-steps
    testq %rdi, %rdi
    jz 100f

1:  # half-step
    # Row loop: i from 1 to n-2
    movl $1, %ecx    # ecx = i

2:  # row loop
    cmpl %r14d, %ecx
    jg 3f            # i > n-2, done

    # Compute row_base = rbx * i
    movq %rbx, %rax
    imulq %rcx, %rax     # rax = 8*n * i

    # Row pointers:
    # src_row_i   = r8 + rax       -> r11
    # src_row_im1 = r8 + rax - rbx -> r12
    # src_row_ip1 = r8 + rax + rbx -> r13
    # dst_row_i   = r9 + rax       -> r14... wait, r14 is n-2!

    # Conflict: r14 is n-2. Let me use a different register.
    # I'll use r14 for dst_row_i and reload n-2 when needed, or use a different register.

    # Let me use:
    # r11 = src_row_i
    # r12 = src_row_im1
    # r13 = src_row_ip1
    # r14 = dst_row_i  (I'll reload n-2 as needed, but n-2 is in... I saved it in r14 originally)

    # This is a problem. Let me use rbp for n-2.
    # Actually, let me just use a different register for dst_row_i.
    # I'll use: r11, r12, r13 for the three source row pointers,
    # and compute dst_row_i on the fly or use another register.

    # Let me use:
    # r11 = src_row_im1
    # r12 = src_row_i
    # r13 = src_row_ip1
    # r14 = dst_row_i
    # And I'll store n-2 in a different place. Let me use r15 for n-2 and recompute num_vec.

    # Actually, let me just reload n-2 from rsi each time it's needed. n is in rsi.

    # For the row loop condition: i <= n-2, i.e., i < n-1
    # I can compare ecx with n-1 = rsi - 1
    # Or precompute n-1.

    # Let me just use rsi - 1 for the comparison.

    # OK here's my final register plan:
    # rsi = n (input, preserved)
    # r8  = source pointer
    # r9  = destination pointer
    # r10 = scratch (row base = 8*n*i)
    # r11 = src_row_im1
    # r12 = src_row_i
    # r13 = src_row_ip1
    # r14 = dst_row_i
    # r15 = num_vec_groups (saved)
    # rbx = 8*n (saved)
    # rax = scratch
    # rcx = i (row index)
    # rdx = k (vector group index) or col (scalar column)

    # n-2 can be computed as rsi - 2 when needed.
    # num_vec_groups is in r15.

    # Let me redo:
    # For row loop: i from 1 to n-2, i.e., ecx from 1 to rsi-2
    # Compare: ecx < rsi-1, i.e., ecx <= rsi-2

    # I'll compare ecx with (rsi - 1) and use jl, or compare with rsi-2 and use jle.

    # Let me compute n-2 in a scratch and compare.

    # Actually, I'll just compare ecx + 1 < rsi, i.e., ecx < rsi - 1
    # Which is: inc ecx, cmp rsi, jle, dec ecx - ugly.
    # Or: cmp rsi-1, ecx, jge

    # Let me precompute n-1 in a register. I'll use r10 temporarily.

    # For this half-step:
    movl $1, %ecx    # i = 1

2:  # row loop
    # Check: i < n-1  (i.e., i <= n-2)
    # n-1 = rsi - 1
    cmpq %rsi, %rcx   # this compares 64-bit rcx with rsi, but ecx is 32-bit
    # Better: cmpl %esi, %ecx doesn't work directly since I need n-1

    # Let me just compare i <= n-2:
    # n-2 is in... I'll compute: rsi - 2
    # Or I can compare i < n-1:
    # (i < n-1) <=> (i+1 < n) <=> (rcx < rsi) if I extend
    # But rcx might not be zero-extended properly.

    # Let me just do:
    movl %esi, %eax
    decl %eax         # eax = n-1
    cmpl %eax, %ecx
    jge 3f            # if i >= n-1, done (i > n-2)

    # Compute row_base = 8*n * i
    movq %rbx, %rax
    imulq %rcx, %rax     # rax = 8*n * i  (rcx is zero-extended since it's a small positive)

    # Set up row pointers
    leaq (%r8, %rax), %r12     # r12 = src_row_i
    leaq -8(%r12), %r11        # No! I need to subtract rbx, not 8
    # Let me do it properly:
    movq %r12, %r11
    subq %rbx, %r11            # r11 = src_row_im1
    movq %r12, %r13
    addq %rbx, %r13            # r13 = src_row_ip1
    leaq (%r9, %rax), %r14     # r14 = dst_row_i

    # Vector part: k from 0 to num_vec_groups-1
    movq %r15, %rdx    # rdx = k (counting up)

    testq %rdx, %rdx
    jz 4f              # if num_vec_groups == 0, skip to scalar

5:  # vector group loop
    cmpq %r15, %rdx
    jge 4f

    # offset = 8 * (1 + 4*rdx) = 8 + 32*rdx
    movq %rdx, %rax
    shlq $5, %rax       # rax = 32 * k
    addq $8, %rax       # rax = 8 + 32*k

    # Load and compute
    vmovupd (%r12, %rax), %ymm0     # centre
    vmovupd -8(%r12, %rax), %ymm1   # left
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd 8(%r12, %rax), %ymm1    # right
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd (%r11, %rax), %ymm1     # above
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd (%r13, %rax), %ymm1     # below
    vaddpd %ymm1, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0     # * 0.2

    vmovupd %ymm0, (%r14, %rax)

    incq %rdx
    jmp 5b

4:  # Scalar part: col from (1 + 4*num_vec_groups) to n-2
    # first_col = 1 + 4 * r15
    movq %r15, %rax
    shlq $2, %rax
    addq $1, %rax
    movq %rax, %rdx    # rdx = col

    # last_col = n-2 = rsi - 2
    # Loop while col <= n-2

7:  # scalar loop
    movq %rsi, %rax
    subq $2, %rax
    cmpq %rax, %rdx
    jg 8f

    # offset = 8 * rdx
    movq %rdx, %rax
    shlq $3, %rax

    vmovsd (%r12, %rax), %xmm0     # centre
    vmovsd -8(%r12, %rax), %xmm1   # left
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 8(%r12, %rax), %xmm1    # right
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd (%r11, %rax), %xmm1     # above
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd (%r13, %rax), %xmm1     # below
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm15, %xmm0, %xmm0    # * 0.2

    vmovsd %xmm0, (%r14, %rax)

    incq %rdx
    jmp 7b

8:  # Done with row
    incq %rcx
    jmp 2b

3:  # Done with all rows
    # Swap source and destination
    movq %r8, %rax
    movq %r9, %r8
    movq %rax, %r9

    decq %rdi
    jnz 1b

100:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size jacobi2d, .-jacobi2d
