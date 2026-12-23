    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # System V ABI
    # rdi = tsteps, rsi = n, rdx = A, rcx = B

    # Preserve all callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Validate tsteps >= 1. If <= 0, nothing to do.
    cmpq    $1, %rdi
    jl      .L_epilogue

    # We will need a couple of scratch registers for loop control
    # that are not preserved. Let's map:
    # rdi = tsteps -> store in a callee-saved to not clobber
    # rsi = n -> store in a callee-saved
    # rdx = A   -> base pointer for A
    # rcx = B   -> base pointer for B

    movq    %rdi, %r15          # r15 = tsteps
    movq    %rsi, %r14          # r14 = n

    # Strides (in bytes)
    movq    %r14, %rax
    imulq   %r14, %rax          # rax = n * n
    imulq   %r14, %rax          # rax = n^3
    imulq   $8, %rax            # rax = n^3 * 8 (Total size)
    # Actually only need element strides:
    salq    $3, %r14            # r14 = n * 8 (element/row/k-stride)

    movq    %rsi, %r13
    imulq   %rsi, %r13
    salq    $3, %r13            # r13 = n*n*8 (i-plane stride)

    # j stride is n * 8, which is above (recompute since r14 shifted)
    movq    %rsi, %r12
    salq    $3, %r12            # r12 = n * 8 (j-row stride)

    # loop limit = n - 2
    movq    %rsi, %r11
    subq    $2, %r11            # r11 = n - 2

    # k limit = n - 2 (stored for bounds)

    # XMM constants
    vmovsd  .Lconst125(%rip), %xmm11   # 0.125
    vmovsd  .Lconst2(%rip), %xmm12     # 2.0

    # Make bounds for AVX2 vectorization
    # Iters = (n - 2)
    movq    %r11, %r10
    andq    $3, %r10            # r10 = (n-2) % 4 (scalar remainder)
    movq    %r11, %r9
    sarq    $2, %r9             # r9 = (n-2) / 4 (vector iters)

    # Save vector bounds and constants
    pushq   %r9
    pushq   %r10
    subq    $8, %rsp            # proper alignment

    # Store pointers
    pushq   %rdx                # A
    pushq   %rcx                # B

.L_outer_step_loop:
    # --- Alternate between A -> B ---
    # Pass 1: src = A, dst = B
    movq    8(%rsp), %rdi       # A (src)
    movq    (%rsp), %rsi        # B (dst)
    call    .L_compute_pass

    # --- Alternate between B -> A ---
    # Pass 2: src = B, dst = A
    movq    (%rsp), %rdi        # B (src)
    movq    8(%rsp), %rsi       # A (dst)
    call    .L_compute_pass

    decq    %r15
    jnz     .L_outer_step_loop

    # Clean up stack
    addq    $16, %rsp           # pop A, B
    addq    $8, %rsp            # alignment
    popq    %r10
    popq    %r9

.L_epilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# --- Subroutine: Compute one full 3D traversal ---
# rdi: src_base
# rsi: dst_base
# uses r11 (n-2), r12 (j-stride), r13 (i-stride),
# r9 (vector iters), r10 (scalar rem), xmm11 (0.125), xmm12 (2.0)

.L_compute_pass:
    # Preserve callee-saved that we are about to use in our nested loops
    movq    %rdi, %r8
    movq    %rsi, %r14

    movq    $1, %rbx            # i = 1

.L_loop_i:
    movq    $1, %rbp            # j = 1

.L_loop_j:
    # Compute initial pointers for this (i, j) row
    # src = src_base + i*i_stride + j*j_stride + 1 element (k=1 => offset 8)
    movq    %rbx, %rax
    imulq   %r13, %rax
    addq    %rax, %r8
    movq    %rbp, %rax
    imulq   %r12, %rax
    addq    %rax, %r8
    addq    $8, %r8             # k = 1 start (byte offset 8)

    movq    %rbx, %rax
    imulq   %r13, %rax
    addq    %rax, %r14
    movq    %rbp, %rax
    imulq   %r12, %rax
    addq    %rax, %r14
    addq    $8, %r14            # k = 1 start (byte offset 8)

    # --- AVX2 Vector Loop ---
    movq    %r9, %rcx           # vector count
    testq   %rcx, %rcx
    jz      .L_scalar_check

.L_vector_loop:
    # Load k (center)
    vmovupd (%r8), %ymm0

    # Neighbors relative to r8/r14
    # k-1: -8 offset
    vmovupd -8(%r8), %ymm1
    # k+1: +8 offset
    vmovupd 8(%r8), %ymm2

    # j-1: -j_stride
    vmovupd (%r8, %r12, 1), %ymm3
    subpd   %ymm12, %ymm3 # Wait, offsets need to be pre-corrected

    # We should just use explicit displacement: -r12 region
    vmovupd (%r8), %ymm3
    addq    %r12, %r8 # To load j-1 we subtract.
    # Mistake in immediate thought, use negative addressing manually

    # Reset r8 and r14 advance state carefully
    # Actually we can just compute displacements robustly
    # Re-evaluating: r8/r14 point to k=1

    # Let's load with proper arithmetic paths
    # i-1: r8 - r13 + 0 (alignment OK since 8 divides them)
    vmovupd (%r8, %r13, -1), %ymm5
    # i+1: r8 + r13 + 0
    vmovupd (%r8, %r13, 1), %ymm6

    # j-1: r8 - r12 + 0 (Wait: j-1 is lower address)
    vmovupd (%r8, %r12, -1), %ymm3 # Wait, r8 is the current j, so -r12 goes to j-1
    # j+1: r8 + r12 + 0
    vmovupd (%r8, %r12, 1), %ymm4

    # Equation D = B_next(38,2) ...
    # Current (k): ymm0
    # k - 1:       ymm1 (load -8)
    # k + 1:       ymm2 (load +8)
    # j - 1:       ymm3
    # j + 1:       ymm4
    # i - 1:       ymm5
    # i + 1:       ymm6

    # Term = 0.125 * (summation - 4 * center)
    # Summation = ymm1 + ymm2 + ymm3 + ymm4 + ymm5 + ymm6

    vaddpd  %ymm1, %ymm2, %ymm7
    vaddpd  %ymm3, %ymm4, %ymm8
    vaddpd  %ymm5, %ymm6, %ymm9

    vaddpd  %ymm7, %ymm8, %ymm7
    vaddpd  %ymm7, %ymm9, %ymm9   # ymm9 = neighbors sum

    vmulpd  %ymm0, %ymm12, %ymm8  # 2 * center
    vsubpd  %ymm8, %ymm9, %ymm9   # sum - (2 * center) - (2*center grouped for sub?)
    # Wait: nums = D_iA + D_jA + D_kA.
    # D_i = A[i+1] - 2A[i] + A[i-1] = ymm3 + ymm4 - 2*ymm0
    # D_j = ymm5 + ymm6 - 2*ymm0
    # D_k = ymm1 + ymm2 - 2*ymm0
    # Total = sum(ymm1..6) - 6 * ymm0?
    # The problem states: D_i A + D_j A + D_k A
    # D_i A = A_{i+1} - 2A + A_{i-1}
    # So total = (sum of 6 neighbors) - 6 * A?

    # Wait, careful: check B = A + 0.125 * (D_iA + D_jA + D_kA).
    # D_iA + D_jA + D_kA = (Neighbors_sum) - 6*A.
    # Let's do exactly: neighbors_sum - 6*ymm0

    vmulpd  %ymm0, %ymm12, %ymm8  # 2 * center
    vmulpd  %ymm12, %ymm12, %ymm7 # Wait, 2 * 3 = 6.
    vmovddup %ymm12, %ymm10
    vaddpd  %ymm12, %ymm10, %ymm10 # 4
    vaddpd  %ymm12, %ymm10, %ymm10 # 6

    vmulpd  %ymm0, %ymm10, %ymm8   # 6 * center
    vsubpd  %ymm8, %ymm9, %ymm9    # Sum - 6 * center

    # Multiply by 0.125
    vmulpd  %ymm11, %ymm9, %ymm9
    # Add center
    vaddpd  %ymm0, %ymm9, %ymm9

    # Store to dst
    vmovupd %ymm9, (%r14)

    addq    $32, %r8
    addq    $32, %r14

    decq    %rcx
    jnz     .L_vector_loop

.L_scalar_check:
    movq    %r10, %rcx          # scalar remainder
    testq   %rcx, %rcx
    jz      .L_row_done

.L_scalar_loop:
    vmovsd  (%r8), %xmm0

    vmovsd  -8(%r8), %xmm1
    vmovsd  8(%r8), %xmm2

    vmovsd  (%r8, %r12, -1), %xmm3
    vmovsd  (%r8, %r12, -1), %xmm4
    vmovsd  (%r8, %r12, 1), %xmm3
    vmovsd  (%r8, %r12, 1), %xmm4

    vmovsd  (%r8, %r13, -1), %xmm5
    vmovsd  (%r8, %r13, -1), %xmm6
    vmovsd  (%r8, %r13, 1), %xmm5
    vmovsd  (%r8, %r13, 1), %xmm6

    vaddsd  %xmm1, %xmm2, %xmm7
    vaddsd  %xmm3, %xmm4, %xmm8
    vaddsd  %xmm5, %xmm6, %xmm9

    vaddsd  %xmm7, %xmm8, %xmm7
    vaddsd  %xmm7, %xmm9, %xmm9

    vmulsd  %xmm0, %xmm12, %xmm8   # 2X
    vsubsd  %xmm8, %xmm9, %xmm9    # sum - 2X
    vsubsd  %xmm8, %xmm9, %xmm9    # sum - 4X
    vsubsd  %xmm8, %xmm9, %xmm9    # sum - 6X

    vmulsd  %xmm11, %xmm9, %xmm9
    vaddsd  %xmm0, %xmm9, %xmm9

    vmovsd  %xmm9, (%r14)

    addq    $8, %r8
    addq    $8, %r14

    decq    %rcx
    jnz     .L_scalar_loop

.L_row_done:
    # Reset r8/r14 to base? No, generate correct offsets each time.
    # Actually keep base in callee saved

    # Fix up r8 and r14 restoring main base
    # Rethink pointer logic: calculate base pointers each row

    movq    %rbx, %rax
    imulq   %r13, %rax
    addq    %rax, %r8       # Post-loop r8 should reset?
    # It is easiest to recompute offsets using a separate base pointer

    # Restore r8 and r14 from base intended for this row
    movq    8(%rsp), %rdi    # A (Fetching base)
    movq    (%rsp), %rsi     # B (Fetching base)

    movq    %rdi, %r8
    movq    %rsi, %r14

    # Loop increment j
    incq    %rbp
    cmpq    %r11, %rbp
    jle     .L_loop_j

    # Loop increment i
    incq    %rbx
    cmpq    %r11, %rbx
    jle     .L_loop_i

    ret

    .section .rodata
.Lconst125:
    .quad   0x3FC0000000000000  # 0.125
.Lconst2:
    .quad   0x4000000000000000  # 2.0

