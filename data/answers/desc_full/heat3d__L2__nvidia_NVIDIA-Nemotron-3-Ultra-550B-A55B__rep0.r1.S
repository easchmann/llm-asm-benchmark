.section .rodata
.align 32
c_0_125:
    .double 0.125
c_2_0:
    .double 2.0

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

    # Register assignment (System V AMD64 calling convention):
    # RDI = tsteps, RSI = n, RDX = A, RCX = B
    movq    %rsi, %rbx            # RBX = n (callee-saved)
    movq    %rdx, %r12            # R12 = src base pointer (A)
    movq    %rcx, %r13            # R13 = dst base pointer (B)
    movq    %rdi, %r14            # R14 = tsteps counter

    # Compute plane_stride = n * 8 (bytes)
    movq    %rbx, %rax
    shlq    $3, %rax
    movq    %rax, %r15            # R15 = plane_stride
    # neg_plane_stride = -plane_stride
    movq    %r15, %rdi
    negq    %rdi                  # RDI = neg_plane_stride

    # Compute row_stride = n * n * 8
    movq    %rbx, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax
    movq    %rax, %rbp            # RBP = row_stride
    # neg_row_stride = -row_stride
    movq    %rbp, %r11
    negq    %r11                  # R11 = neg_row_stride

    # Load constants into YMM14 (0.125) and YMM15 (2.0)
    vbroadcastsd c_0_125(%rip), %ymm14
    vbroadcastsd c_2_0(%rip), %ymm15

.tstep_loop:
    # Two half-steps per tstep: src->dst, then swap and repeat
    movq    $2, %r10              # R10 = half-step counter (2)

.half_step_loop:
    # ============ 3D Stencil Kernel (src=%r12, dst=%r13) ============
    # Loop i from 1 to n-2
    movq    $1, %r8               # R8 = i

.i_loop:
    # Check i < n-1
    movq    %rbx, %rcx
    decq    %rcx                  # RCX = n-1
    cmpq    %rcx, %r8
    jge     .i_loop_end

    # Compute i * row_stride -> RSI
    movq    %r8, %rsi
    imulq   %rbp, %rsi            # RSI = i * row_stride

    # Loop j from 1 to n-2
    movq    $1, %r9               # R9 = j

.j_loop:
    # Check j < n-1
    movq    %rbx, %rcx
    decq    %rcx                  # RCX = n-1
    cmpq    %rcx, %r9
    jge     .j_loop_end

    # Compute j * plane_stride -> RAX
    movq    %r9, %rax
    imulq   %r15, %rax            # RAX = j * plane_stride
    addq    %rsi, %rax            # RAX = i*row_stride + j*plane_stride
    addq    $8, %rax              # +8 bytes for k=1

    # Source and destination pointers for k=1
    leaq    (%r12,%rax), %rax     # RAX = src pointer (center, k=1)
    leaq    (%r13,%rax), %rdx     # RDX = dst pointer (center, k=1)

    # ---------- Vectorized k-loop (step 4) ----------
    # Save RSI (i*row_stride) across k-loop
    pushq   %rsi

    # Trip count = (n - 2) / 4
    movq    %rbx, %rcx
    subq    $2, %rcx              # n - 2
    movq    %rcx, %rsi            # RSI = n-2 (temp)
    shrq    $2, %rcx              # RCX = trip_count
    # Scalar end pointer = start_ptr + (n-2)*8
    shlq    $3, %rsi              # RSI = (n-2)*8
    addq    %rax, %rsi            # RSI = scalar_end_ptr (exclusive)

    # If no vector iterations, skip to scalar loop
    testq   %rcx, %rcx
    jz      .scalar_loop_entry

.vec_loop:
    # Load 7 stencil points (4 doubles each)
    vmovupd (%rax), %ymm0             # center
    vmovupd -8(%rax), %ymm1           # left (k-1)
    vmovupd 8(%rax), %ymm2            # right (k+1)
    vmovupd (%rax,%rdi), %ymm3        # up (j-1)     [neg_plane_stride]
    vmovupd (%rax,%r15), %ymm4        # down (j+1)   [plane_stride]
    vmovupd (%rax,%r11), %ymm5        # front (i-1)  [neg_row_stride]
    vmovupd (%rax,%rbp), %ymm6        # back (i+1)   [row_stride]

    # D_k = left + right - 2*center
    vaddpd  %ymm2, %ymm1, %ymm7       # ymm7 = left + right
    vmulpd  %ymm15, %ymm0, %ymm8      # ymm8 = 2 * center
    vsubpd  %ymm8, %ymm7, %ymm7       # ymm7 = D_k

    # D_j = up + down - 2*center
    vaddpd  %ymm4, %ymm3, %ymm3       # ymm3 = up + down
    vsubpd  %ymm8, %ymm3, %ymm3       # ymm3 = D_j
    vaddpd  %ymm3, %ymm7, %ymm7       # ymm7 = D_k + D_j

    # D_i = front + back - 2*center
    vaddpd  %ymm6, %ymm5, %ymm5       # ymm5 = front + back
    vsubpd  %ymm8, %ymm5, %ymm5       # ymm5 = D_i
    vaddpd  %ymm5, %ymm7, %ymm7       # ymm7 = Laplacian

    # Update: center + 0.125 * Laplacian
    vmulpd  %ymm14, %ymm7, %ymm7      # 0.125 * Laplacian
    vaddpd  %ymm7, %ymm0, %ymm0       # center + update

    # Store to destination
    vmovupd %ymm0, (%rdx)

    # Advance pointers by 4 doubles (32 bytes)
    addq    $32, %rax
    addq    $32, %rdx

    decq    %rcx
    jnz     .vec_loop

.scalar_loop_entry:
    # ---------- Scalar cleanup k-loop ----------
    # RAX = current src pointer, RDX = current dst pointer
    # RSI = scalar_end_ptr (exclusive)

.scalar_loop:
    cmpq    %rsi, %rax
    jge     .scalar_loop_end

    # Scalar loads
    vmovsd  (%rax), %xmm0             # center
    vmovsd  -8(%rax), %xmm1           # left
    vmovsd  8(%rax), %xmm2            # right
    vmovsd  (%rax,%rdi), %xmm3        # up
    vmovsd  (%rax,%r15), %xmm4        # down
    vmovsd  (%rax,%r11), %xmm5        # front
    vmovsd  (%rax,%rbp), %xmm6        # back

    # D_k = left + right - 2*center
    vaddsd  %xmm2, %xmm1, %xmm7
    vmulsd  %xmm15, %xmm0, %xmm8      # 2*center
    vsubsd  %xmm8, %xmm7, %xmm7       # D_k

    # D_j = up + down - 2*center
    vaddsd  %xmm4, %xmm3, %xmm3
    vsubsd  %xmm8, %xmm3, %xmm3       # D_j
    vaddsd  %xmm3, %xmm7, %xmm7       # D_k + D_j

    # D_i = front + back - 2*center
    vaddsd  %xmm6, %xmm5, %xmm5
    vsubsd  %xmm8, %xmm5, %xmm5       # D_i
    vaddsd  %xmm5, %xmm7, %xmm7       # Laplacian

    # Update
    vmulsd  %xmm14, %xmm7, %xmm7      # 0.125 * Laplacian
    vaddsd  %xmm7, %xmm0, %xmm0       # center + update

    vmovsd  %xmm0, (%rdx)

    addq    $8, %rax
    addq    $8, %rdx
    jmp     .scalar_loop

.scalar_loop_end:
    # Restore RSI (i*row_stride)
    popq    %rsi

    incq    %r9                     # j++
    jmp     .j_loop

.j_loop_end:
    incq    %r8                     # i++
    jmp     .i_loop

.i_loop_end:
    # ============ End of Kernel ============

    # Swap src and dst pointers for next half-step
    xchgq   %r12, %r13
    decq    %r10
    jnz     .half_step_loop

    decq    %r14
    jnz     .tstep_loop

# Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
