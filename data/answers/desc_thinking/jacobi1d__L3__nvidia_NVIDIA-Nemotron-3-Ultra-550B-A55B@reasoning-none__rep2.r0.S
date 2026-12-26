.section .text
.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    # Registers:
    # rdi: tsteps
    # rsi: n
    # rdx: A (double *)
    # rcx: B (double *)

    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        # tsteps
    movq    %rsi, %r14        # n
    movq    %rdx, %r13        # A
    movq    %rcx, %r12        # B

    # Loop over tsteps
.L_tsteps_loop:
    decq    %r15
    js      .L_tsteps_done    # if tsteps < 0, exit (though tsteps >= 1)

    # --- Step 1: B[1:n-2] = (A[0:n-3] + A[1:n-2] + A[2:n-1]) / 3.0 ---
    movq    %r13, %rdi        # src A
    movq    %r12, %rsi        # dst B
    movq    %r14, %rdx        # n
    call    .L_update_step

    # --- Step 2: A[1:n-2] = (B[0:n-3] + B[1:n-2] + B[2:n-1]) / 3.0 ---
    movq    %r12, %rdi        # src B
    movq    %r13, %rsi        # dst A
    movq    %r14, %rdx        # n
    call    .L_update_step

    testq   %r15, %r15
    jg      .L_tsteps_loop

.L_tsteps_done:
    # Epilogue: restore callee-saved registers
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
.L_update_step:
    # Check if vectorized loop is possible (n >= 5 for at least one interior vector element)
    # Actually, we need n-2 >= 4 for one full ymm vector in interior.
    # But scalar handles small n. Let's just check if n > 3.
    cmpq    $3, %rdx
    jle     .L_update_done      # n <= 3, no interior elements to update (n>=3 guaranteed, so n==3 means 1 interior element)

    # Precompute 1/3.0 in ymm register
    vmovsd  .LC_one_third(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [1/3, 1/3, 1/3, 1/3]

    # Pointers
    leaq    8(%rdi), %r8        # src+1 (start of interior src for dst[1])
    leaq    16(%rdi), %r9       # src+2 (start of interior src for dst[1] right neighbor)
    # rdi is src (src[0] for dst[1] left neighbor)
    leaq    8(%rsi), %r10       # dst+1 (start of interior dst)

    # Number of interior elements: n - 2
    movq    %rdx, %rax
    subq    $2, %rax            # rax = n - 2
    # Vector loop count: (n-2) / 4
    movq    %rax, %rcx
    shrq    $2, %rcx            # rcx = vector_count
    testq   %rcx, %rcx
    jz      .L_scalar_loop      # No full vectors

.L_vector_loop:
    # Load src[i-1], src[i], src[i+1] for 4 elements
    vmovupd (%rdi), %ymm1       # src[i-1] .. src[i+2]
    vmovupd (%r8), %ymm2        # src[i] .. src[i+3]
    vmovupd (%r9), %ymm3        # src[i+1] .. src[i+4]

    # Sum = src[i-1] + src[i]
    vaddpd  %ymm2, %ymm1, %ymm4
    # Sum += src[i+1]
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

    # Remaining scalar elements
    # rem = (n-2) % 4
    movq    %rax, %rcx
    andq    $3, %rcx
    jz      .L_update_done

.L_scalar_loop:
    # rdi points to src[i-1], r8 to src[i], r9 to src[i+1], r10 to dst[i]
    # Load 3 scalars
    vmovsd  (%rdi), %xmm1
    vmovsd  (%r8), %xmm2
    vmovsd  (%r9), %xmm3

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1

    vmovsd  %xmm1, (%r10)

    addq    $8, %rdi
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10

    decq    %rcx
    jnz     .L_scalar_loop

.L_update_done:
    vzeroupper
    ret

.section .rodata
.align 8
.LC_one_third:
    .long 0x55555555  # 0.33333333333333331 in double (lower 32 bits)
    .long 0x3FD55555  # upper 32 bits
