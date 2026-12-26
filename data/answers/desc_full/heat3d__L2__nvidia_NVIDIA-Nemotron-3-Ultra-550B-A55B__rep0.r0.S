.section .rodata
.align 32
c_0_125:
    .double 0.125, 0.125, 0.125, 0.125
c_2_0:
    .double 2.0, 2.0, 2.0, 2.0

.section .text
.align 16
.globl heat3d
.type heat3d, @function
heat3d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment:
    # RBX = n
    # RBP = row_stride (n*n*8)
    # R12 = src pointer (ping-pongs between A and B)
    # R13 = dst pointer (ping-pongs between B and A)
    # R14 = tsteps counter
    # R15 = plane_stride (n*8)
    # R10 = n_minus_1 (loop bound for i, j)
    # R11 = half-step counter (2 per tstep)

    movq    %rsi, %rbx            # n
    movq    %rdx, %r12            # A (initial src)
    movq    %rcx, %r13            # B (initial dst)
    movq    %rdi, %r14            # tsteps

    # Compute strides
    leaq    (%rbx,%rbx,8), %r15   # n*8 (plane_stride) -- wait, n*8 bytes. n is in rbx. lea (rbx, rbx, 8) = 9*rbx. Wrong.
    # Correct: plane_stride = n * 8
    movq    %rbx, %rax
    shlq    $3, %rax              # n * 8
    movq    %rax, %r15            # R15 = plane_stride

    # row_stride = n * n * 8
    movq    %rbx, %rax
    imulq   %rbx, %rax            # n * n
    shlq    $3, %rax              # * 8
    movq    %rax, %rbp            # RBP = row_stride

    # n_minus_1 = n - 1
    leaq    -1(%rbx), %r10        # R10 = n - 1

    # Load constants into YMM14 (0.125) and YMM15 (2.0)
    vbroadcastsd c_0_125(%rip), %ymm14
    vbroadcastsd c_2_0(%rip), %ymm15

.tstep_loop:
    # Two half-steps per tstep: src->dst, then swap and repeat
    movq    $2, %r11              # half-step counter

.half_step_loop:
    # ============ 3D Stencil Kernel (src=%r12, dst=%r13) ============
    # Loop i from 1 to n-2 (i < n-1)
    movq    $1, %r8               # i = 1

.i_loop:
    cmpq    %r10, %r8             # i < n-1 ?
    jge     .i_loop_end

    # Compute i * row_stride
    movq    %r8, %rax
    imulq   %rbp, %rax            # RAX = i * row_stride

    # Loop j from 1 to n-2
    movq    $1, %r9               # j = 1

.j_loop:
    cmpq    %r10, %r9             # j < n-1 ?
    jge     .j_loop_end

    # Compute j * plane_stride
    movq    %r9, %rdx
    imulq   %r15, %rdx            # RDX = j * plane_stride

    # Base offset for k=1: i*row_stride + j*plane_stride + 8 (bytes)
    leaq    8(%rax,%rdx), %rsi    # RSI = byte offset for (i, j, 1)

    # Source and Destination pointers for k=1
    leaq    (%r12,%rsi), %rax     # RAX = src center pointer (k=1)
    leaq    (%r13,%rsi), %rdx     # RDX = dst center pointer (k=1)

    # ---------- Vectorized k-loop (step 4) ----------
    # Trip count = (n - 2) / 4
    movq    %rbx, %rcx
    subq    $2, %rcx              # n - 2
    shrq    $2, %rcx              # / 4
    jz      .scalar_loop_entry    # No vector iterations

    # Vector loop end pointer (exclusive)
    leaq    (%rax,%rcx,8), %rsi   # RSI = src_ptr + trip_count*32 (since 4*8=32)
    # Note: %rcx is trip_count. %rax is current src_ptr.
    # We need end_ptr = start_ptr + trip_count * 32.
    # leaq (%rax, %rcx, 8) -> rax + rcx*8. But we need *32. So scale 4.
    leaq    (%rax,%rcx,4), %rsi   # RSI = end_ptr (rax + rcx*32)

.vec_loop:
    # Load 7 stencil points (4 doubles each)
    vmovupd (%rax), %ymm0             # center
    vmovupd -8(%rax), %ymm1           # left (k-1)
    vmovupd 8(%rax), %ymm2            # right (k+1)
    vmovupd (%rax,%r15,1), %ymm3      # down (j+1)  [+plane_stride]
    vmovupd (%rax,%r15,-1), %ymm4     # up (j-1)    [-plane_stride] -> use (%rax,%r15,-1) is invalid. Use -(%r15).
    vmovupd -%r15(%rax), %ymm4        # up (j-1)
    vmovupd (%rax,%rbp,1), %ymm5      # back (i+1)  [+row_stride]
    vmovupd -%rbp(%rax), %ymm6        # front (i-1) [-row_stride]

    # D_k = left + right - 2*center
    vaddpd  %ymm2, %ymm1, %ymm7       # ymm7 = left + right
    vmulpd  %ymm15, %ymm0, %ymm8      # ymm8 = 2 * center
    vsubpd  %ymm8, %ymm7, %ymm7       # ymm7 = (left+right) - 2*center = D_k

    # D_j = up + down - 2*center
    vaddpd  %ymm3, %ymm4, %ymm3       # ymm3 = up + down
    vsubpd  %ymm8, %ymm3, %ymm3       # ymm3 = (up+down) - 2*center = D_j
    vaddpd  %ymm3, %ymm7, %ymm7       # ymm7 = D_k + D_j

    # D_i = front + back - 2*center
    vaddpd  %ymm5, %ymm6, %ymm5       # ymm5 = front + back
    vsubpd  %ymm8, %ymm5, %ymm5       # ymm5 = (front+back) - 2*center = D_i
    vaddpd  %ymm5, %ymm7, %ymm7       # ymm7 = Laplacian = D_i + D_j + D_k

    # Update: center + 0.125 * Laplacian
    vmulpd  %ymm14, %ymm7, %ymm7      # 0.125 * Laplacian
    vaddpd  %ymm7, %ymm0, %ymm0       # center + update

    # Store to destination
    vmovupd %ymm0, (%rdx)

    # Advance pointers by 4 doubles (32 bytes)
    addq    $32, %rax
    addq    $32, %rdx

    cmpq    %rsi, %rax
    jne     .vec_loop

.scalar_loop_entry:
    # ---------- Scalar cleanup k-loop ----------
    # RAX = current src pointer (first unprocessed k)
    # Limit: k <= n-2. Address limit = base_k0 + (n-1)*8
    # base_k0 = rax - 8 (address of k=0 for this i,j)
    # limit_ptr = (rax - 8) + (n-1)*8 = rax + (n-2)*8
    movq    %rbx, %rsi
    subq    $2, %rsi                # n - 2
    leaq    (%rax,%rsi,8), %rsi     # RSI = scalar end pointer (exclusive)

.scalar_loop:
    cmpq    %rsi, %rax
    jge     .scalar_loop_end

    # Scalar loads (XMM registers)
    vmovsd  (%rax), %xmm0           # center
    vmovsd  -8(%rax), %xmm1         # left
    vmovsd  8(%rax), %xmm2          # right
    vmovsd  -%r15(%rax), %xmm3      # up
    vmovsd  (%rax,%r15), %xmm4      # down
    vmovsd  -%rbp(%rax), %xmm5      # front
    vmovsd  (%rax,%rbp), %xmm6      # back

    # D_k = left + right - 2*center
    vaddsd  %xmm2, %xmm1, %xmm7
    vmulsd  %xmm15, %xmm0, %xmm8    # 2*center (low 64b of ymm15)
    vsubsd  %xmm8, %xmm7, %xmm7     # D_k

    # D_j = up + down - 2*center
    vaddsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm8, %xmm3, %xmm3     # D_j
    vaddsd  %xmm3, %xmm7, %xmm7     # D_k + D_j

    # D_i = front + back - 2*center
    vaddsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm8, %xmm5, %xmm5     # D_i
    vaddsd  %xmm5, %xmm7, %xmm7     # Laplacian

    # Update
    vmulsd  %xmm14, %xmm7, %xmm7    # 0.125 * Laplacian
    vaddsd  %xmm7, %xmm0, %xmm0     # center + update

    vmovsd  %xmm0, (%rdx)

    addq    $8, %rax
    addq    $8, %rdx
    jmp     .scalar_loop

.scalar_loop_end:
    incq    %r9                     # j++
    jmp     .j_loop

.j_loop_end:
    incq    %r8                     # i++
    jmp     .i_loop

.i_loop_end:
    # ============ End of Kernel ============

    # Swap src and dst pointers for next half-step
    xchgq   %r12, %r13
    decq    %r11
    jnz     .half_step_loop

    decq    %r14
    jnz     .tstep_loop

# Epilogue
.pop_regs:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
