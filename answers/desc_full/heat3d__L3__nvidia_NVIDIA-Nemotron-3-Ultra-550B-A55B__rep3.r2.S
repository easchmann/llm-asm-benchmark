.code64
.section .rodata
.align 32
c_0_125:
    .double 0.125
c_neg6:
    .double -6.0

.section .text
.globl heat3d
.type heat3d, @function
.align 16
heat3d:
    # ------------------------------------------------------------
    # Prologue: Save callee-saved registers and allocate stack frame
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Stack: 6*8 = 48 bytes. RSP % 16 == 0.
    # Allocate 80 bytes for spill slots (8 slots * 8 = 64, plus 16 padding for 32-byte alignment safety)
    # Total stack = 128 bytes (32-byte aligned).
    subq    $80, %rsp

    # ------------------------------------------------------------
    # Argument Setup & Constant Initialization
    # RDI = tsteps, RSI = n, RDX = A, RCX = B
    # ------------------------------------------------------------
    movq    %rdi, %r12        # r12 = half_steps (will multiply by 2)
    salq    $1, %r12          # r12 = 2 * tsteps

    movq    %rsi, %rbp        # rbp = n
    movq    %rdx, %r13        # r13 = global_src (A initially)
    movq    %rcx, %r14        # r14 = global_dst (B initially)

    # Compute strides in bytes
    # stride_i = n * n * 8
    movq    %rbp, %rax
    imulq   %rbp, %rax        # rax = n*n
    salq    $3, %rax          # rax *= 8
    movq    %rax, %r15        # r15 = stride_i_bytes (callee saved)

    # stride_j = n * 8
    movq    %rbp, %rax
    salq    $3, %rax          # rax = n*8
    movq    %rax, %rbx        # rbx = stride_j_bytes (callee saved)

    # n_interior = n - 2
    subq    $2, %rbp          # rbp = n_interior (i_loop counter, callee saved)

    # vec_count = n_interior / 4, rem = n_interior % 4
    movq    %rbp, %rax
    shrq    $2, %rax
    movq    %rax, 0(%rsp)     # stack[0] = vec_count
    movq    %rbp, %rax
    andq    $3, %rax
    movq    %rax, 8(%rsp)     # stack[8] = rem

    # Broadcast constants to YMM registers
    vbroadcastsd c_0_125(%rip), %ymm0   # ymm0 = 0.125
    vbroadcastsd c_neg6(%rip),  %ymm1   # ymm1 = -6.0

    # ------------------------------------------------------------
    # Main Half-Step Loop (2 * tsteps iterations)
    # ------------------------------------------------------------
.half_step_loop:
    # Swap global_src and global_dst for ping-pong
    # r13 <-> r14
    movq    %r13, %rax
    movq    %r14, %r13
    movq    %rax, %r14

    # Initialize Plane Base Pointers for i=1 (first interior plane)
    # src_i_base   = global_src + stride_i
    leaq    (%r13, %r15), %rax
    movq    %rax, 32(%rsp)        # stack[32] = src_i_base

    # dst_i_base   = global_dst + stride_i
    leaq    (%r14, %r15), %rax
    movq    %rax, 40(%rsp)        # stack[40] = dst_i_base

    # im1_i_base   = global_src (i=0 plane)
    movq    %r13, 48(%rsp)        # stack[48] = im1_i_base

    # i_i_base     = global_src + stride_i (i=1 plane, used for jm1 at j=1)
    movq    32(%rsp), %rax
    movq    %rax, 56(%rsp)        # stack[56] = i_i_base

    # ip1_i_base   = global_src + 2*stride_i (i=2 plane)
    leaq    (%r13, %r15, 2), %rax
    movq    %rax, 64(%rsp)        # stack[64] = ip1_i_base

    # i_loop counter (n_interior) is in rbp
    testq   %rbp, %rbp
    jz      .half_step_done       # Should not happen as n>=3

.i_loop:
    # Load Plane Bases into working registers for j-loop
    # rsi = src_j_base, rdi = dst_j_base
    # r8  = im1_j_base, r9  = ip1_j_base
    # r11 = i_jm1_base (starts as i_i_base for j=1)
    movq    32(%rsp), %rsi        # src_i_base
    movq    40(%rsp), %rdi        # dst_i_base
    movq    48(%rsp), %r8         # im1_i_base
    movq    64(%rsp), %r9         # ip1_i_base
    movq    56(%rsp), %r11        # i_i_base

    # Advance to j=1 (first interior column): add stride_j
    addq    %rbx, %rsi
    addq    %rbx, %rdi
    addq    %rbx, %r8
    addq    %rbx, %r9
    addq    %rbx, %r11

    # Initialize j_loop counter on stack
    movq    %rbp, 16(%rsp)        # stack[16] = j_count

.j_loop:
    # Load vec_count and rem
    movq    0(%rsp), %rcx         # vec_count
    testq   %rcx, %rcx
    jz      .k_scalar_start

    # k_offset starts at 8 (k=1 element offset in bytes)
    movq    $8, %rdx

.k_vec_loop:
    # Compute i_jp1_base = i_jm1_base + 2*stride_j
    leaq    (%r11, %rbx, 2), %rax

    # Load 7 neighbor vectors + center
    # Offsets: km1=-8, k=0, kp1=+8
    vmovupd -8(%rsi, %rdx), %ymm2   # km1 (src)
    vmovupd (%rsi, %rdx), %ymm3     # k   (src center)
    vmovupd 8(%rsi, %rdx), %ymm4    # kp1 (src)
    vmovupd (%r8, %rdx), %ymm5      # im1
    vmovupd (%r9, %rdx), %ymm6      # ip1
    vmovupd (%r11, %rdx), %ymm7     # jm1
    vmovupd (%rax, %rdx), %ymm8     # jp1

    # sum_neighbors = im1 + ip1 + jm1 + jp1 + km1 + kp1
    vaddpd  %ymm5, %ymm6, %ymm9     # im1 + ip1
    vaddpd  %ymm7, %ymm8, %ymm10    # jm1 + jp1
    vaddpd  %ymm9, %ymm10, %ymm9    # im1+ip1+jm1+jp1
    vaddpd  %ymm2, %ymm4, %ymm10    # km1 + kp1
    vaddpd  %ymm9, %ymm10, %ymm9    # sum_neighbors (ymm9)

    # tmp = center * (-6.0) + sum_neighbors  (FMA: ymm3 * ymm1 + ymm9 -> ymm9)
    vfmadd231pd %ymm3, %ymm1, %ymm9

    # tmp *= 0.125
    vmulpd  %ymm0, %ymm9, %ymm9

    # result = center + tmp
    vaddpd  %ymm3, %ymm9, %ymm9

    # Store result
    vmovupd %ymm9, (%rdi, %rdx)

    # Next vector (4 doubles = 32 bytes)
    addq    $32, %rdx
    decq    %rcx
    jnz     .k_vec_loop

.k_scalar_start:
    movq    8(%rsp), %rcx         # rem
    testq   %rcx, %rcx
    jz      .j_loop_advance

.k_scalar_loop:
    leaq    (%r11, %rbx, 2), %rax

    vmovsd  -8(%rsi, %rdx), %xmm2
    vmovsd  (%rsi, %rdx), %xmm3
    vmovsd  8(%rsi, %rdx), %xmm4
    vmovsd  (%r8, %rdx), %xmm5
    vmovsd  (%r9, %rdx), %xmm6
    vmovsd  (%r11, %rdx), %xmm7
    vmovsd  (%rax, %rdx), %xmm8

    vaddsd  %xmm5, %xmm6, %xmm9
    vaddsd  %xmm7, %xmm8, %xmm10
    vaddsd  %xmm9, %xmm10, %xmm9
    vaddsd  %xmm2, %xmm4, %xmm10
    vaddsd  %xmm9, %xmm10, %xmm9
    vfmadd231sd %xmm3, %xmm1, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vaddsd  %xmm3, %xmm9, %xmm9
    vmovsd  %xmm9, (%rdi, %rdx)

    addq    $8, %rdx
    decq    %rcx
    jnz     .k_scalar_loop

.j_loop_advance:
    # Advance all j-line base pointers by stride_j for next j
    addq    %rbx, %rsi
    addq    %rbx, %rdi
    addq    %rbx, %r8
    addq    %rbx, %r9
    addq    %rbx, %r11

    # Decrement j_count
    decq    16(%rsp)
    jnz     .j_loop

    # --------------------------------------------------------
    # End of j_loop. Advance Plane Bases for next i.
    # --------------------------------------------------------
    # We have 5 plane bases saved at 32, 40, 48, 56, 64(%rsp)
    # Each advances by stride_i (%r15)
    addq    %r15, 32(%rsp)   # src_i_base
    addq    %r15, 40(%rsp)   # dst_i_base
    addq    %r15, 48(%rsp)   # im1_i_base
    addq    %r15, 56(%rsp)   # i_i_base
    addq    %r15, 64(%rsp)   # ip1_i_base

    # Decrement i_loop counter (rbp)
    decq    %rbp
    jnz     .i_loop

.half_step_done:
    # Decrement half_step counter (r12)
    decq    %r12
    jnz     .half_step_loop

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    addq    $80, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
