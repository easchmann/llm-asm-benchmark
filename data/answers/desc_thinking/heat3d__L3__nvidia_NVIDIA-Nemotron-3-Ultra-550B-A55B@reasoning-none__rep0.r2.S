.text
.align 16
.globl heat3d
.type heat3d, @function

heat3d:
    # ---------------------------------------------------------
    # Register mapping (System V AMD64 ABI):
    #   rdi = tsteps
    #   rsi = n
    #   rdx = A
    #   rcx = B
    # ---------------------------------------------------------
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15          # r15 = tsteps
    movq    %rsi, %r14          # r14 = n
    movq    %rdx, %r12          # r12 = A base
    movq    %rcx, %r13          # r13 = B base

    # Precompute stride = n * n
    movq    %r14, %r11
    imulq   %r14, %r11          # r11 = stride = n^2

    # Precompute byte strides
    movq    %r14, %r10
    shlq    $3, %r10            # r10 = n * 8 (byte stride for j)
    movq    %r11, %r9
    shlq    $3, %r9             # r9 = stride * 8 (byte stride for i)

    # Constant 0.125
    movl    $0x3fc00000, %eax
    vmovd   %eax, %xmm0
    vbroadcastss %xmm0, %ymm15  # ymm15 = 0.125

    # Save stride_i_bytes (r9) to stack to free r9
    pushq   %r9                 # [rsp] = stride_i_bytes (n^2 * 8)

.L_tstep_loop:
    # Ping-pong pointers
    movq    %r12, %r8           # src = A
    movq    %r13, %rsi          # dst = B
    movl    $2, %ecx            # sub-steps = 2

.L_substep_loop:
    # r8 = src, rsi = dst
    # r14 = n
    # r10 = n*8
    # r11 = n^2
    # [rsp] = n^2*8
    # r15 = tsteps
    # ymm15 = 0.125

    movq    $1, %rdx            # i = 1
.L_i_loop:
    movq    $1, %rdi            # j = 1
.L_j_loop:
    # Compute row base offset: ((i * n + j) * n) * 8 = i*(n^2*8) + j*(n*8)
    movq    %rdx, %rax          # i
    imulq   (%rsp), %rax        # i * stride_i_bytes
    movq    %rdi, %rbx          # j
    imulq   %r10, %rbx          # j * stride_j_bytes
    addq    %rbx, %rax          # row_byte_offset

    leaq    (%r8,%rax), %rbp    # src_row = src + offset
    leaq    (%rsi,%rax), %r12   # dst_row = dst + offset (r12 callee-saved, saved at top)

    movq    $1, %rcx            # k = 1
.L_k_loop:
    # Load Center vector (k .. k+3)
    vmovupd (%rbp,%rcx,8), %ymm0

    # Load X-neighbors for 4-wide stencil
    # Left:  k-1, k,   k+1, k+2  -> offset -8
    # Right: k+1, k+2, k+3, k+4  -> offset 32 (4*8)
    vmovupd -8(%rbp,%rcx,8), %ymm1      # X Left
    vmovupd 32(%rbp,%rcx,8), %ymm2      # X Right

    # Load Y-neighbors (j-1, j+1 rows)
    # Y+ row (j+1)
    leaq    (%rbp,%r10), %r9            # r9 = src_row + stride_j
    vmovupd (%r9,%rcx,8), %ymm3         # Y+ Center
    vmovupd -8(%r9,%rcx,8), %ymm4       # Y+ Left
    vmovupd 32(%r9,%rcx,8), %ymm5       # Y+ Right

    # Y- row (j-1)
    leaq    (%rbp,%r10), %r9
    subq    %r10, %r9
    subq    %r10, %r9                   # r9 = src_row - stride_j
    vmovupd (%r9,%rcx,8), %ymm6         # Y- Center
    vmovupd -8(%r9,%rcx,8), %ymm7       # Y- Left
    vmovupd 32(%r9,%rcx,8), %ymm8       # Y- Right

    # Load Z-neighbors (i-1, i+1 planes)
    movq    (%rsp), %r9                 # plane_stride = n^2*8
    # Z+ plane (i+1)
    leaq    (%rbp,%r9), %r13            # r13 = src_row + plane_stride
    vmovupd (%r13,%rcx,8), %ymm9        # Z+ Center
    vmovupd -8(%r13,%rcx,8), %ymm10     # Z+ Left
    vmovupd 32(%r13,%rcx,8), %ymm11     # Z+ Right

    # Z- plane (i-1)
    leaq    (%rbp,%r9), %r13
    subq    %r9, %r13
    subq    %r9, %r13                   # r13 = src_row - plane_stride
    vmovupd (%r13,%rcx,8), %ymm12       # Z- Center
    vmovupd -8(%r13,%rcx,8), %ymm13     # Z- Left
    vmovupd 32(%r13,%rcx,8), %ymm14     # Z- Right

    # ---------------------------------------------------------
    # Compute Laplacian Sum = Sum(Left + Right - 2*Center) for X,Y,Z
    # = Sum(Left+Right) - 6*Center
    # ---------------------------------------------------------
    # Sum Left+Right pairs
    vaddpd  %ymm1, %ymm2, %ymm1         # X sum
    vaddpd  %ymm4, %ymm5, %ymm4         # Y+ sum
    vaddpd  %ymm7, %ymm8, %ymm7         # Y- sum
    vaddpd  %ymm10, %ymm11, %ymm10      # Z+ sum
    vaddpd  %ymm13, %ymm14, %ymm13      # Z- sum

    # Accumulate SumNeighbors = Sum(Left+Right)
    vaddpd  %ymm4, %ymm1, %ymm1         # + Y+
    vaddpd  %ymm7, %ymm1, %ymm1         # + Y-
    vaddpd  %ymm10, %ymm1, %ymm1        # + Z+
    vaddpd  %ymm13, %ymm1, %ymm1        # + Z-  => ymm1 = SumNeighbors

    # ---------------------------------------------------------
    # Result = Center + 0.125 * (SumNeighbors - 6*Center)
    #        = 0.25*Center + 0.125*SumNeighbors
    # ---------------------------------------------------------
    # Reload 0.25 constant (ymm14 was clobbered)
    vmovsd  .LC0_25(%rip), %xmm14
    vbroadcastsd %xmm14, %ymm14         # ymm14 = 0.25

    vmulpd  %ymm14, %ymm0, %ymm0        # ymm0 = 0.25 * Center
    vmulpd  %ymm15, %ymm1, %ymm1        # ymm1 = 0.125 * SumNeighbors
    vaddpd  %ymm1, %ymm0, %ymm0         # ymm0 = Result

    # Store Result
    vmovupd %ymm0, (%r12,%rcx,8)

    addq    $4, %rcx                    # k += 4
    cmpq    %r14, %rcx                  # Compare with n
    jl      .L_k_loop

    # Next j
    incq    %rdi
    cmpq    %r14, %rdi
    jl      .L_j_loop

    # Next i
    incq    %rdx
    cmpq    %r14, %rdx
    jl      .L_i_loop

    # Swap src/dst for next sub-step
    xchgq   %r8, %rsi
    decl    %ecx
    jnz     .L_substep_loop

    # Next tstep
    decq    %r15
    jnz     .L_tstep_loop

.L_exit:
    # Clean up stack (pop stride_i_bytes)
    addq    $8, %rsp

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 16
.LC0_25:
    .long 0x3fd00000    # 0.25
    .long 0
    .long 0
    .long 0

.size heat3d, .-heat3d
