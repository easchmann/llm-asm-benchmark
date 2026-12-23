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
    pushq   %r15
    
    # Save original arguments
    movq    %rdi, %r15                      # r15 = tsteps
    movq    %rsi, %r14                      # r14 = n
    movq    %rdx, %r13                      # r13 = A base
    movq    %rcx, %r12                      # r12 = B base

    # Load constants
    movsd    .Lone_third(%rip), %xmm15        # scalar 1/3 for tail
    vbroadcastsd .Lone_third(%rip), %ymm14   # vector 1/3 for AVX

    # Compute vector count and tail count
    movq    %r14, %rax                      # n
    subq    $2, %rax                        # n-2 = M
    movq    %rax, %rbx                      # rbx = M
    shrq    $2, %rbx                        # rbx = M/4 = vec_count
    movq    %rbx, %r11                      # r11 = vec_count
    imulq   $4, %r11, %r11                  # r11 = 4*vec_count (elements)
    movq    %rax, %r10                      # r10 = M
    subq    %r11, %r10                      # r10 = tail_count

    # Prepare pointers for vector loop starting at index 1
    leaq    8(%r13), %r8                    # r8 = A+8  (A[1])
    leaq    8(%r12), %r9                    # r9 = B+8  (B[1])

    # Compute tail start pointers
    movq    %rbx, %rax                      # vec_count
    imulq   $32, %rax, %rax                # 32*vec_count (bytes offset for 4 elements per vector)
    leaq    (%r8,%rax), %rsi               # A_tail = A+8+32*vec_count = A[1+4*vec_count]
    leaq    (%r9,%rax), %rdi               # B_tail = B+8+32*vec_count = B[1+4*vec_count]

    # Main outer loop
    movq    %r15, %r11                      # r11 = tsteps (outer loop counter)
    
.Ltstep_loop:
    # Check if we have vector elements
    testq   %rbx, %rbx
    jz      .Lskip_vectors

    # Step 1: B[1..] = (A[i-1]+A[i]+A[i+1])/3 (vector part)
    movq    %r8, %rax                       # A pointer for reading
    movq    %r9, %rcx                       # B pointer for writing
    movq    %rbx, %rdx                      # vec_count

.Lvec_b_step:
    vmovupd -8(%rax), %ymm0                # A[i-1..i+2]
    vmovupd (%rax), %ymm1                  # A[i..i+3]
    vmovupd 8(%rax), %ymm2                 # A[i+1..i+4]
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx)                  # store to B[i..i+3]

    addq    $32, %rax
    addq    $32, %rcx
    decq    %rdx
    jnz     .Lvec_b_step

    # Step 2: A[1..] = (B[i-1]+B[i]+B[i+1])/3 (vector part)
    movq    %r9, %rax                       # B pointer for reading
    movq    %r8, %rcx                       # A pointer for writing
    movq    %rbx, %rdx                      # vec_count

.Lvec_a_step:
    vmovupd -8(%rax), %ymm0                # B[i-1..i+2]
    vmovupd (%rax), %ymm1                  # B[i..i+3]
    vmovupd 8(%rax), %ymm2                 # B[i+1..i+4]
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm14, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx)                  # store to A[i..i+3]

    addq    $32, %rax
    addq    $32, %rcx
    decq    %rdx
    jnz     .Lvec_a_step

.Lskip_vectors:
    # Step 1 scalar tail: B_tail = (A[i-1]+A[i]+A[i+1])/3
    testq   %r10, %r10
    jz      .Lskip_tail1
    movq    %rsi, %rax                     # A_tail pointer
    movq    %rdi, %rcx                     # B_tail pointer
    movq    %r10, %rdx                     # tail_count

.Lscalar_b_step:
    movsd   -8(%rax), %xmm0                # A[i-1]
    addsd   (%rax), %xmm0                  # + A[i]
    addsd   8(%rax), %xmm0                 # + A[i+1]
    mulsd   %xmm15, %xmm0                  # * (1/3)
    movsd   %xmm0, (%rcx)                  # B[i]
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdx
    jnz     .Lscalar_b_step
.Lskip_tail1:

    # Step 2 scalar tail: A_tail = (B[i-1]+B[i]+B[i+1])/3
    testq   %r10, %r10
    jz      .Lskip_tail2
    movq    %rsi, %rcx                     # A_tail pointer (write)
    movq    %rdi, %rax                     # B_tail pointer (read)
    movq    %r10, %rdx                     # tail_count

.Lscalar_a_step:
    movsd   -8(%rax), %xmm0                # B[i-1]
    addsd   (%rax), %xmm0                  # + B[i]
    addsd   8(%rax), %xmm0                 # + B[i+1]
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%rcx)                  # A[i]
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdx
    jnz     .Lscalar_a_step
.Lskip_tail2:

    decq    %r11
    jnz     .Ltstep_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lone_third:
    .double 0.33333333333333333333

    .section .note.GNU-stack,"",@progbits
