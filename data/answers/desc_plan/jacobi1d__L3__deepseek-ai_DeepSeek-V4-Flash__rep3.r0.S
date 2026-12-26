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
    # M = n - 2 interior elements
    leaq    -2(%rsi), %r10                  # r10 = n - 2
    movq    %r10, %r11                      # r11 = M (used later)
    shrq    $2, %r11                        # r11 = M / 4 (number of vectors)
    movq    %r11, %r14                      # save vec_count
    imulq   $4, %r11, %r11                  # r11 = 4*vec_count

    # If M < 4, skip vector loop entirely
    testq   %r11, %r11
    jz      .Lscalar_start

    # Prepare pointers for the vector loop
    # Start at index i=1 → byte offset 8.
    leaq    8(%rdx), %r9                    # A + 8  (A[1])
    leaq    8(%rcx), %r8                    # B + 8  (B[1])
    movq    %r9, %r12                       # r12 = A pointer for reading (will advance)
    movq    %r8, %r13                       # r13 = B pointer for reading (will advance)

    # Outer loop over tsteps
    movq    %rdi, %rbx                      # rbx = tsteps counter

.Ltstep_loop:
    # ---- Step 1: B[1..n-2] = (A[i-1]+A[i]+A[i+1])/3 ----
    # We'll use r12 as pointer to A[i], r13 as destination pointer
    # For reading A[i-1], we load from r12-8, A[i] from r12, A[i+1] from r12+8
    movq    %r9, %r12                       # reset A pointer to A+8
    movq    %r8, %r13                       # reset B pointer to B+8
    movq    %r14, %r10                      # r10 = vec_count

.Lvec_b_step:
    # Load three consecutive A vectors:
    vmovupd -8(%r12), %ymm0                # A[i-1 .. i+2]
    vmovupd (%r12), %ymm1                  # A[i   .. i+3]
    vmovupd 8(%r12), %ymm2                 # A[i+1 .. i+4]
    vaddpd  %ymm0, %ymm1, %ymm3            # sum = v0 + v1
    vaddpd  %ymm2, %ymm3, %ymm3            # sum += v2
    vmulpd  %ymm14, %ymm3, %ymm3           # sum * (1/3)
    vmovupd %ymm3, (%r13)                  # store to B[i..i+3]

    # Advance pointers
    addq    $32, %r12                      # next A block
    addq    $32, %r13                      # next B block
    decq    %r10
    jnz     .Lvec_b_step

    # ---- Step 2: A[1..n-2] = (B[i-1]+B[i]+B[i+1])/3 ----
    # Now we read from B and write to A.
    # Reset pointers: B pointer to B+8, A pointer to A+8
    movq    %r8, %r12                       # r12 = B pointer (for reading)
    movq    %r9, %r13                       # r13 = A pointer (for writing)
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

    # Decrement tsteps counter
    decq    %rbx
    jnz     .Ltstep_loop

    # ---- Scalar part (only if M % 4 != 0) ----
    # r11 = 4*vec_count (number of elements already processed per array)
    # The scalar tail handles indices from (4*vec_count+1) to (n-2)
    jmp     .Lscalar_done   # if no remainder, skip

.Lscalar_start:
    # If vector loop skipped, we start from index 1 with all elements
    movq    $1, %r10                        # index i = 1
    jmp     .Lscalar_entry

.Lscalar_entry:
    # Compute scalar tail count = M - 4*vec_count = n - 2 - 4*vec_count
    subq    %r11, %r10                      # already set: r10 = index where tail starts = 1 + 4*vec_count
    # Actually we need to set r10 = 1 + 4*vec_count, r11 = M - 4*vec_count
    # We'll organize differently: we'll loop over the remaining elements.

    # Let's recompute: tail_count = M - 4*vec_count
    movq    %r10, %r11                      # r11 = M (=n-2) (we had r10 = M)
    subq    %r14, %r11                      # r11 = M - vec_count*4? No, we need M - 4*vec_count.
    # Better: we already have r14 = vec_count. Compute tail = n-2 - 4*vec_count.
    # We'll set r11 = tail_count.
    movq    $0, %r11                        # will fill later

    # Let's reorganize: after the vector loop, we need to handle remaining elements.
    # We'll come here only if M % 4 != 0.
    # Compute tail_count = M - 4*vec_count
    movq    %r10, %r11                      # r10 still holds M from earlier (n-2)
    imulq   $4, %r14, %r13                  # r13 = 4*vec_count
    subq    %r13, %r11                      # r11 = tail_count

    # Pointer start: index = 1 + 4*vec_count
    movq    %r14, %r10
    shlq    $5, %r10                        # r10 = 32 * vec_count (bytes offset)
    leaq    8(%rdx), %r12                   # A+8
    addq    %r10, %r12                      # A + 8 + 32*vec_count = A[1+4*vec_count]
    leaq    8(%rcx), %r13                   # B+8
    addq    %r10, %r13                      # B[1+4*vec_count]

    # Outer loop for scalar
    movq    %rdi, %rbx                      # tsteps counter

.Lscalar_tstep_loop:
    # Step 1 scalar: B[i] = (A[i-1]+A[i]+A[i+1])/3
    movq    %r11, %r10                      # r10 = tail_count
    movq    %r12, %rax                      # r12 = temp A pointer
    movq    %r13, %rcx                      # r13 = temp B pointer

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

    # Step 2 scalar: A[i] = (B[i-1]+B[i]+B[i+1])/3
    movq    %r11, %r10                      # tail_count
    movq    %r12, %rax                      # A pointer (will write)
    movq    %r13, %rcx                      # B pointer (will read)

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

.Lscalar_done:
    # Epilogue
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
    .align 8
.Lone_third:
    .double 0.33333333333333333333
    .size jacobi1d, .-jacobi1d
