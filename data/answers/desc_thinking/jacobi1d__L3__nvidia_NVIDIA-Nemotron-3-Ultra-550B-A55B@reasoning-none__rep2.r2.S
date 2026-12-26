.section .text
.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    # Registers (System V AMD64 ABI):
    # rdi: tsteps
    # rsi: n
    # rdx: A (double *)
    # rcx: B (double *)

    # Prologue: save callee-saved registers we use
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        # r15 = tsteps
    movq    %rsi, %r14        # r14 = n
    movq    %rdx, %r13        # r13 = A
    movq    %rcx, %r12        # r12 = B

    # Precompute 1/3.0 in ymm0
    vmovsd  .LC_one_third(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [1/3, 1/3, 1/3, 1/3]

.L_tsteps_loop:
    # Check loop counter (tsteps >= 1 guaranteed, but decrement first)
    decq    %r15
    js      .L_tsteps_done    # exit if tsteps < 0

    # --- Step 1: B[1:n-2] = (A[i-1] + A[i] + A[i+1]) / 3.0 ---
    # Arguments for .L_update_step: rdi=src, rsi=dst, rdx=n
    movq    %r13, %rdi        # src = A
    movq    %r12, %rsi        # dst = B
    movq    %r14, %rdx        # n
    call    .L_update_step

    # --- Step 2: A[1:n-2] = (B[i-1] + B[i] + B[i+1]) / 3.0 ---
    movq    %r12, %rdi        # src = B
    movq    %r13, %rsi        # dst = A
    movq    %r14, %rdx        # n
    call    .L_update_step

    # Continue loop if tsteps > 0
    testq   %r15, %r15
    jg      .L_tsteps_loop

.L_tsteps_done:
    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

# Helper function: update dst[1:n-2] = (src[i-1] + src[i] + src[i+1]) / 3.0
# Arguments:
#   rdi: src (double *)
#   rsi: dst (double *)
#   rdx: n (long)
# Clobbers: rax, rcx, r8, r9, r10, r11, xmm0-xmm5, ymm0-ymm5
# Preserves: rdi, rsi, rdx, rbx, rbp, r12-r15
.L_update_step:
    # rdi = src, rsi = dst, rdx = n
    # Save incoming args if needed? No, we can overwrite them.

    # Calculate pointers for vector loop
    # src_left  = src (index i-1 for dst[i])
    # src_mid   = src + 8 (index i)
    # src_right = src + 16 (index i+1)
    # dst_ptr   = dst + 8 (index 1)

    leaq    8(%rdi), %r8        # src_mid
    leaq    16(%rdi), %r9       # src_right
    leaq    8(%rsi), %r10       # dst_ptr (dst+1)

    # Number of interior elements = n - 2
    movq    %rdx, %rax
    subq    $2, %rax            # rax = n - 2
    jle     .L_update_done      # Should not happen as n >= 3, but safe

    # Vector loop count = (n-2) / 4
    movq    %rax, %rcx
    shrq    $2, %rcx            # rcx = vector_count
    testq   %rcx, %rcx
    jz      .L_scalar_loop      # No full vectors

.L_vector_loop:
    # Load 4 doubles each from src_left, src_mid, src_right
    vmovupd (%rdi), %ymm1       # src[i-1 .. i+2]
    vmovupd (%r8), %ymm2        # src[i .. i+3]
    vmovupd (%r9), %ymm3        # src[i+1 .. i+4]

    # Sum = src_left + src_mid
    vaddpd  %ymm2, %ymm1, %ymm4
    # Sum += src_right
    vaddpd  %ymm3, %ymm4, %ymm4

    # Multiply by 1/3
    vmulpd  %ymm0, %ymm4, %ymm4

    # Store to dst
    vmovupd %ymm4, (%r10)

    # Advance pointers by 4 elements (32 bytes)
    addq    $32, %rdi
    addq    $32, %r8
    addq    $32, %r9
    addq    $32, %r10

    decq    %rcx
    jnz     .L_vector_loop

    # Remaining scalar elements: rem = (n-2) % 4
    movq    %rax, %rcx
    andq    $3, %rcx
    jz      .L_update_done

.L_scalar_loop:
    # Load 3 scalars
    vmovsd  (%rdi), %xmm1       # src[i-1]
    vmovsd  (%r8), %xmm2        # src[i]
    vmovsd  (%r9), %xmm3        # src[i+1]

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1

    vmovsd  %xmm1, (%r10)       # dst[i]

    addq    $8, %rdi
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10

    decq    %rcx
    jnz     .L_scalar_loop

.L_update_done:
    ret

.section .rodata
.align 8
.LC_one_third:
    .long 0x55555555
    .long 0x3FD55555

