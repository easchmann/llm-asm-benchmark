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
    vmovddup Lconst_02(%rip), %ymm15

    # Precompute:
    # n-1 in r14 (for row loop comparison)
    movq %rsi, %rax
    subq $1, %rax
    movq %rax, %r14

    # num_vec = (n-2) / 4 in r15
    movq %rsi, %rax
    subq $2, %rax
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
    # Check: i < n-1 (i.e., i <= n-2)
    cmpl %r14d, %ecx
    jge 3f

    # Compute row_base = 8*n * i
    movq %rbx, %rax
    imulq %rcx, %rax     # rax = 8*n * i

    # Set up row pointers
    leaq (%r8, %rax), %r12     # r12 = src_row_i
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
