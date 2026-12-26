.section .rodata
.align 32
inv3:
    .double 0.3333333333333333, 0.3333333333333333, 0.3333333333333333, 0.3333333333333333

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Assign arguments to callee-saved registers for the outer loop
    movq    %rdi, %r12        # tsteps
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # B

    # Broadcast 1/3.0 to ymm4
    vbroadcastsd inv3(%rip), %ymm4

    # Precompute vector iteration count and remainder for inner loops (n-2 elements)
    movq    %r13, %rax        # n
    subq    $2, %rax          # n-2
    movq    $4, %rcx
    xorq    %rdx, %rdx
    divq    %rcx              # rax = vec_count, rdx = rem
    movq    %rax, %rbx        # vec_count (callee-saved)
    movq    %rdx, %rbp        # rem (callee-saved)

    # Outer loop over tsteps
.Louter:
    # ==================== First inner loop: B[i] = (A[i-1]+A[i]+A[i+1])/3 ====================
    movq    %rbx, %r10        # vector counter
    movq    %rbp, %r11        # remainder counter
    movq    $1, %rsi          # index i starts at 1

    testq   %r10, %r10
    jz      .Lscalar1

.Lvec1:
    # Load three overlapping vectors from A (corrected offsets)
    vmovupd -8(%r14,%rsi,8), %ymm0        # A[i-1] .. A[i+2]
    vmovupd (%r14,%rsi,8), %ymm1          # A[i]   .. A[i+3]
    vmovupd 8(%r14,%rsi,8), %ymm2         # A[i+1] .. A[i+4]
    # Sum them
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    # Multiply by 1/3
    vmulpd  %ymm4, %ymm3, %ymm3
    # Store to B
    vmovupd %ymm3, (%r15,%rsi,8)          # B[i] .. B[i+3]

    addq    $4, %rsi
    decq    %r10
    jnz     .Lvec1

.Lscalar1:
    testq   %r11, %r11
    jz      .Ldone1

    # Scalar cleanup for the remaining 1-3 elements
    movq    %r14, %rdi    # A
    movq    %r15, %rcx    # B
.Lscalar_loop1:
    # Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    vmovsd  -8(%rdi,%rsi,8), %xmm0        # A[i-1]
    vaddsd  (%rdi,%rsi,8), %xmm0, %xmm0   # + A[i]
    vaddsd  8(%rdi,%rsi,8), %xmm0, %xmm0  # + A[i+1]
    vmulsd  %xmm4, %xmm0, %xmm0           # * 1/3
    vmovsd  %xmm0, (%rcx,%rsi,8)          # B[i]

    incq    %rsi
    decq    %r11
    jnz     .Lscalar_loop1

.Ldone1:
    # ==================== Second inner loop: A[i] = (B[i-1]+B[i]+B[i+1])/3 ====================
    movq    %rbx, %r10        # vector counter
    movq    %rbp, %r11        # remainder counter
    movq    $1, %rsi          # index i starts at 1

    testq   %r10, %r10
    jz      .Lscalar2

.Lvec2:
    # Load three overlapping vectors from B (corrected offsets)
    vmovupd -8(%r15,%rsi,8), %ymm0        # B[i-1] .. B[i+2]
    vmovupd (%r15,%rsi,8), %ymm1          # B[i]   .. B[i+3]
    vmovupd 8(%r15,%rsi,8), %ymm2         # B[i+1] .. B[i+4]
    vaddpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rsi,8)          # A[i] .. A[i+3]

    addq    $4, %rsi
    decq    %r10
    jnz     .Lvec2

.Lscalar2:
    testq   %r11, %r11
    jz      .Ldone2

    movq    %r15, %rdi    # B
    movq    %r14, %rcx    # A
.Lscalar_loop2:
    vmovsd  -8(%rdi,%rsi,8), %xmm0        # B[i-1]
    vaddsd  (%rdi,%rsi,8), %xmm0, %xmm0   # + B[i]
    vaddsd  8(%rdi,%rsi,8), %xmm0, %xmm0  # + B[i+1]
    vmulsd  %xmm4, %xmm0, %xmm0           # * 1/3
    vmovsd  %xmm0, (%rcx,%rsi,8)          # A[i]

    incq    %rsi
    decq    %r11
    jnz     .Lscalar_loop2

.Ldone2:
    # Decrement tsteps and loop
    decq    %r12
    jnz     .Louter

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d
