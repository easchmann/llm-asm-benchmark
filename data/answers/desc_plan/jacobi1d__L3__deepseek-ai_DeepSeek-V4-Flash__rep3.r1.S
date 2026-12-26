    .text
    .globl jacobi1d
    .type jacobi1d, @function

/* 
   void jacobi1d(long tsteps, long n, double *A, double *B)
   rdi = tsteps, rsi = n, rdx = A, rcx = B
*/

jacobi1d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Load constants
    movapd   .Lone_third(%rip), %xmm15        # scalar 1/3 for tail
    vbroadcastsd .Lone_third(%rip), %ymm14   # vector 1/3 for AVX

    # Compute loop parameters
    leaq    -2(%rsi), %r10                  # r10 = n - 2 = M (number of interior elements)
    movq    %r10, %r11                      # r11 = M
    shrq    $2, %r11                        # r11 = M / 4 = vec_count
    movq    %r11, %r14                      # save vec_count
    imulq   $4, %r11, %r11                  # r11 = 4*vec_count (elements processed by vector loop)

    # Prepare pointers for vector loop starting at index 1 (byte offset 8)
    leaq    8(%rdx), %r9                    # r9 = A + 8  (points to A[1])
    leaq    8(%rcx), %r8                    # r8 = B + 8  (points to B[1])

    # Outer loop counter
    movq    %rdi, %rbx                      # rbx = tsteps

    # If there are no full vectors, skip straight to scalar
    testq   %r14, %r14
    jz      .Lscalar_setup

.Ltstep_loop:
    # ---- Step 1: B[1..] = (A[i-1]+A[i]+A[i+1])/3 ----
    movq    %r9, %r12                       # r12 = A pointer for reading
    movq    %r8, %r13                       # r13 = B pointer for writing
    movq    %r14, %r10                      # r10 = vec_count

.Lvec_b_step:
    vmovupd -8(%r12), %ymm0                # A[i-1 .. i+2]
    vmovupd (%r12), %ymm1                  # A[i   .. i+3]
    vmovupd 8(%r12), %ymm2                 # A[i+1 .. i+4]
    vaddpd  %ymm0, %ymm1, %ymm3            # sum = v0 + v1
    vaddpd  %ymm2, %ymm3, %ymm3            # sum += v2
    vmulpd  %ymm14, %ymm3, %ymm3           # sum * (1/3)
    vmovupd %ymm3, (%r13)                  # store to B[i..i+3]

    addq    $32, %r12
    addq    $32, %r13
    decq    %r10
    jnz     .Lvec_b_step

    # ---- Step 2: A[1..] = (B[i-1]+B[i]+B[i+1])/3 ----
    movq    %r8, %r12                       # r12 = B pointer for reading
    movq    %r9, %r13                       # r13 = A pointer for writing
    movq    %r14, %r10                      # r10 = vec_count

.Lvec_a_step:
    vmovupd -8(%r12), %ymm0                # B[i-1 .. i+2]
    vmovupd (%r12), %ymm1                  # B[i   .. i+3]
    vmovupd 8(%r12), %ymm2                 # B[i+1 .. i+4]
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3
    vmovupd %ymm3, (%r13)                  # store to A[i..i+3]

    addq    $32, %r12
    addq    $32, %r13
    decq    %r10
    jnz     .Lvec_a_step

    decq    %rbx
    jnz     .Ltstep_loop

    # If no remainder, done
    cmpq    %r11, %r10                     # r10 is now 0? Actually we need to check remainder.
    # Better: compute tail_count
    movq    %r10, %r11                     # r10 = 0 after loop? Let's recompute properly.

    # After vector loops, we need to handle remainder. Recompute tail.
    movq    %r14, %r10                     # r10 = vec_count
    shlq    $2, %r10                       # r10 = 4*vec_count
    movq    %r10, %r11                     # r11 = 4*vec_count (elements processed)
    movq    %rsi, %rax                     # rax = n
    subq    $2, %rax                       # rax = n-2 = M
    subq    %r11, %rax                     # rax = M - 4*vec_count = tail_count
    movq    %rax, %r11                     # r11 = tail_count

    testq   %r11, %r11
    jz      .Ldone

    # Setup scalar loop
    movq    %r9, %r12                      # A+8
    addq    %r10, %r12                     # A + 8 + 32*vec_count -> A[1+4*vec_count]
    movq    %r8, %r13                      # B+8
    addq    %r10, %r13                     # B + 8 + 32*vec_count -> B[1+4*vec_count]
    movq    %rdi, %rbx                     # reset tsteps

.Lscalar_tstep_loop:
    # Step 1 scalar
    movq    %r11, %r10                     # tail_count
    movq    %r12, %rax                     # A pointer (read)
    movq    %r13, %rcx                     # B pointer (write)

.Lscalar_b_step:
    movsd   -8(%rax), %xmm0                # A[i-1]
    addsd   (%rax), %xmm0                  # + A[i]
    addsd   8(%rax), %xmm0                 # + A[i+1]
    mulsd   %xmm15, %xmm0                  # * (1/3)
    movsd   %xmm0, (%rcx)                  # B[i] = ...
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r10
    jnz     .Lscalar_b_step

    # Step 2 scalar
    movq    %r11, %r10                     # tail_count
    movq    %r12, %rax                     # A pointer (write)
    movq    %r13, %rcx                     # B pointer (read)

.Lscalar_a_step:
    movsd   -8(%rcx), %xmm0                # B[i-1]
    addsd   (%rcx), %xmm0                  # + B[i]
    addsd   8(%rcx), %xmm0                 # + B[i+1]
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%rax)                  # A[i] = ...
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r10
    jnz     .Lscalar_a_step

    decq    %rbx
    jnz     .Lscalar_tstep_loop

.Ldone:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    # Scalar-only path (no full vectors)
.Lscalar_setup:
    # M = n-2, all elements are scalar
    movq    %rsi, %r11                     # n
    subq    $2, %r11                       # M = n-2
    movq    %rdi, %rbx                     # tsteps
    movq    %r9, %r12                      # A+8
    movq    %r8, %r13                      # B+8

.Lscalar_only_outer:
    # Step 1
    movq    %r11, %r10
    movq    %r12, %rax
    movq    %r13, %rcx
.Lscalar_only_b:
    movsd   -8(%rax), %xmm0
    addsd   (%rax), %xmm0
    addsd   8(%rax), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%rcx)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r10
    jnz     .Lscalar_only_b

    # Step 2
    movq    %r11, %r10
    movq    %r12, %rax
    movq    %r13, %rcx
.Lscalar_only_a:
    movsd   -8(%rcx), %xmm0
    addsd   (%rcx), %xmm0
    addsd   8(%rcx), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%rax)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r10
    jnz     .Lscalar_only_a

    decq    %rbx
    jnz     .Lscalar_only_outer
    jmp     .Ldone

    .section .rodata
    .align 8
.Lone_third:
    .double 0.33333333333333333333

    .size jacobi1d, .-jacobi1d
