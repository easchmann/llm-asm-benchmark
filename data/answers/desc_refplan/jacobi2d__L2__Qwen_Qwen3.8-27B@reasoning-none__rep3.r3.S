    .file   "jacobi2d.S"
    .globl  jacobi2d
    .type   jacobi2d, @function
    .text

    .align 16
.Lconst_0p2:
    .long   0x3e4ccccd, 0x3e4ccccd, 0x3e4ccccd, 0x3e4ccccd

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B

    # Save n
    movq    %rsi, %r14    # r14 = n

    # Compute stride in bytes: 8*n
    movq    %r14, %r10
    salq    $3, %r10      # r10 = 8*n

    # r11 = n - 2 (last interior column index)
    movq    %r14, %r11
    subq    $2, %r11

    # r9 = end column for vector part: 1 + ((n-2) & -4)
    movq    %r14, %rax
    subq    $2, %rax      # rax = n-2
    andq    $-4, %rax     # rax = (n-2) & -4
    addq    $1, %rax      # rax = 1 + ((n-2) & -4) = r9
    movq    %rax, %r9

    # ymm15 = 0.2
    vmovaps .Lconst_0p2(%rip), %ymm15

    # rdi = 2 * tsteps (number of half-steps)
    leaq    0(,%rdi,2), %rdi

    # rdx = source pointer, rcx = destination pointer
    # Initially source = A, dest = B

.Louter_loop:
    testq   %rdi, %rdi
    jle     .Ldone

    decq    %rdi

    # Process all interior rows i = 1 to n-2
    movq    $1, %r8

.Lrow_loop:
    # Check if i <= n-2
    cmpq    %r11, %r8
    jg      .Lswap_and_next

    # Set up row pointers:
    # src_row_i   = source + i * stride
    # src_row_im1 = source + (i-1) * stride
    # src_row_ip1 = source + (i+1) * stride
    # dst_row_i   = dest + i * stride

    movq    %r8, %rax
    imulq   %r10, %rax          # rax = i * 8*n

    leaq    (%rdx,%rax), %r13   # r13 = src_row_i
    leaq    (%rdx,%rax), %rbx
    subq    %r10, %rbx          # rbx = src_row_im1 = rdx + rax - r10
    leaq    (%r13,%r10), %r14   # r14 = src_row_ip1 = src_row_i + r10
    leaq    (%rcx,%rax), %r15   # r15 = dst_row_i

    # Vector part: j from 1 while j < r9, step 4
    movq    $1, %r11            # r11 = j

.Lvec_loop:
    cmpq    %r9, %r11
    jge     .Lscalar_part

    # Load 4 doubles for each of the 5 terms
    # centre: src_row_i + 8*j
    leaq    (%r13,%r11,8), %rax
    vmovupd (%rax), %ymm0       # ymm0 = centre[j..j+3]

    # up: src_row_im1 + 8*j
    leaq    (%rbx,%r11,8), %rax
    vmovupd (%rax), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # down: src_row_ip1 + 8*j
    leaq    (%r14,%r11,8), %rax
    vmovupd (%rax), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # left: src_row_i + 8*(j-1)
    leaq    -8(%r13,%r11,8), %rax
    vmovupd (%rax), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # right: src_row_i + 8*(j+1)
    leaq    8(%r13,%r11,8), %rax
    vmovupd (%rax), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    # Multiply by 0.2
    vmulpd  %ymm15, %ymm0, %ymm0

    # Store to dst_row_i + 8*j
    leaq    (%r15,%r11,8), %rax
    vmovupd %ymm0, (%rax)

    # Advance j by 4
    addq    $4, %r11
    jmp     .Lvec_loop

.Lscalar_part:
    # Scalar part: j from r11 to n-2 (inclusive)
    # r11 is currently >= r9, which is the start of scalar part

.Lscalar_loop:
    # Compare j (r11) with n-2
    cmpq    %r14, %r11
    jge     .Ladvance_row

    # centre: src_row_i + 8*j
    leaq    (%r13,%r11,8), %rax
    movsd   (%rax), %xmm0

    # left: src_row_i + 8*(j-1)
    leaq    -8(%r13,%r11,8), %rax
    movsd   (%rax), %xmm1
    addsd   %xmm1, %xmm0

    # right: src_row_i + 8*(j+1)
    leaq    8(%r13,%r11,8), %rax
    movsd   (%rax), %xmm1
    addsd   %xmm1, %xmm0

    # up: src_row_im1 + 8*j
    leaq    (%rbx,%r11,8), %rax
    movsd   (%rax), %xmm1
    addsd   %xmm1, %xmm0

    # down: src_row_ip1 + 8*j
    leaq    (%r14,%r11,8), %rax
    movsd   (%rax), %xmm1
    addsd   %xmm1, %xmm0

    # Multiply by 0.2
    vmovsd  .Lconst_0p2(%rip), %xmm1
    mulsd   %xmm1, %xmm0

    # Store
    leaq    (%r15,%r11,8), %rax
    movsd   %xmm0, (%rax)

    # Advance j
    incq    %r11
    jmp     .Lscalar_loop

.Ladvance_row:
    # Advance to next row
    incq    %r8
    jmp     .Lrow_loop

.Lswap_and_next:
    # Swap source and destination
    xchgq   %rdx, %rcx
    jmp     .Louter_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size   jacobi2d, .-jacobi2d
