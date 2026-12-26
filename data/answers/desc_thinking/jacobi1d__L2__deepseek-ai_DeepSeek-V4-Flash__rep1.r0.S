    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
jacobi1d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp          # align stack to 16 bytes

    # n must be at least 3.
    # We'll iterate for tsteps in rbx
    mov     %rdi, %rbx        # tsteps counter

    # n is in rsi. We'll use r12 for n-2 (last interior index)
    lea     -2(%rsi), %r12    # r12 = n-2

    # Compute number of elements we can process per iteration with AVX (4 doubles)
    # We'll iterate over indices 1 to n-2 inclusive.
    # For vectorization, we process 4 elements at a time starting at i=1.
    # If n-2 < 4, fallback to scalar.

    cmp     $4, %r12
    jl      .Lscalar_start

    # Vectorized main loop
    # We'll process indices 1,2,3,4 ... up to n-3 (inclusive) in chunks of 4.
    # After the vector loop, handle the remainder (if any) with scalar code.

    mov     %r12, %r13        # r13 = n-2 (last interior index)
    sub     $3, %r13          # r13 = n-5, last index for vector start + 3
    # Actually, to vectorize for i=1..(n-4), we need at least 4 elements.
    # So we'll loop for i = 1 while i+3 <= n-2  => i <= n-5.
    # That's r13 = n-5 as the last starting index.

    mov     $1, %r14          # current i (start index)
    lea     -4(%rdx), %r15    # r15 = A - 4, for easy offset addressing
    lea     -4(%rcx), %r9     # r9 = B - 4

.Lvector_loop:
    # Load A[i-1], A[i], A[i+1] for i = r14 (and i+1, i+2, i+3)
    # We'll load from A + (i-1) four doubles: A[i-1..i+2]
    vmovupd -4(%rdx,%r14,8), %ymm0   # A[i-1]..A[i+2] (4 doubles)
    # Load A[i]..A[i+3] for second part (we'll need A[i], A[i+1], A[i+2], A[i+3])
    vmovupd (%rdx,%r14,8), %ymm1     # A[i]..A[i+3]
    # Load A[i+1]..A[i+4] for third part
    vmovupd 4(%rdx,%r14,8), %ymm2    # A[i+1]..A[i+4]

    # Compute sum = A[i-1] + A[i] + A[i+1] for each of the 4 positions.
    # For position i: use A[i-1] + A[i] + A[i+1]
    # For i+1: use A[i] + A[i+1] + A[i+2]
    # etc.
    vaddpd  %ymm0, %ymm1, %ymm3      # tmp = A[i-1]..A[i+2] + A[i]..A[i+3]
    vaddpd  %ymm2, %ymm3, %ymm3      # + A[i+1]..A[i+4]
    vmulpd  .Lone_third(%rip), %ymm3, %ymm0   # B[i..i+3] = sum/3

    # Store to B[i..i+3]
    vmovupd %ymm0, (%rcx,%r14,8)

    # Now compute the second phase: A[i..i+3] from B values
    # B[i-1]..B[i+2], B[i]..B[i+3], B[i+1]..B[i+4]
    vmovupd -4(%rcx,%r14,8), %ymm1   # B[i-1]..B[i+2]
    vmovupd (%rcx,%r14,8), %ymm2     # B[i]..B[i+3]
    vmovupd 4(%rcx,%r14,8), %ymm3    # B[i+1]..B[i+4]

    vaddpd  %ymm1, %ymm2, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmulpd  .Lone_third(%rip), %ymm4, %ymm4   # A[i..i+3] = sum/3

    vmovupd %ymm4, (%rdx,%r14,8)

    # Advance i by 4
    add     $4, %r14
    cmp     %r13, %r14
    jle     .Lvector_loop

    # After vector loop, r14 = last vector start index + 4
    # We need to handle scalar remainder from r14 to n-2 inclusive.
    jmp     .Lscalar_after_vector

.Lscalar_start:
    mov     $1, %r14

.Lscalar_after_vector:
    # Scalar loop from r14 to n-2
    cmp     %r12, %r14
    jg      .Ldone

.Lscalar_loop:
    # Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    movsd   -8(%rdx,%r14,8), %xmm0   # A[i-1]
    addsd   (%rdx,%r14,8), %xmm0     # + A[i]
    addsd   8(%rdx,%r14,8), %xmm0    # + A[i+1]
    mulsd   .Lone_third_scalar(%rip), %xmm0
    movsd   %xmm0, (%rcx,%r14,8)     # store B[i]

    # Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    movsd   -8(%rcx,%r14,8), %xmm0   # B[i-1]
    addsd   (%rcx,%r14,8), %xmm0     # + B[i]
    addsd   8(%rcx,%r14,8), %xmm0    # + B[i+1]
    mulsd   .Lone_third_scalar(%rip), %xmm0
    movsd   %xmm0, (%rdx,%r14,8)     # store A[i]

    inc     %r14
    cmp     %r12, %r14
    jle     .Lscalar_loop

.Ldone:
    # Restore registers and return
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
    .align 32
.Lone_third:
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
    .double 0.33333333333333333333
.Lone_third_scalar:
    .double 0.33333333333333333333
    .size   jacobi1d, .-jacobi1d
