.file   "jacobi1d.S"
.text
.globl  jacobi1d
.type   jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# RDI = tsteps
# RSI = n
# RDX = A
# RCX = B

jacobi1d:
    # Check if tsteps == 0
    testq   %rdi, %rdi
    jz      .Lreturn

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        # tsteps
    movq    %rsi, %r14        # n
    movq    %rdx, %r12        # A
    movq    %rcx, %r13        # B

    # Precompute constants
    leaq    -2(%r14), %rbx    # n - 2 (loop count)
    leaq    -16(%r12, %r14, 8), %r8   # A + 8*(n-2) (end address for loop)
    leaq    -16(%r13, %r14, 8), %r9   # B + 8*(n-2) (end address for loop)

    # Constant 1/3
    movabsq $0x3fd5555555555555, %rax   # 1.0/3.0 as double
    vmovsd  %rax, %xmm4
    vbroadcastsd %xmm4, %ymm4           # Broadcast 1/3 to all lanes of ymm4

.Ltsteps_loop:
    # --- First loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i = 1..n-2 ---
    # Vectorized with AVX2 (4 doubles per iteration)
    leaq    (%r12), %rdi          # A
    leaq    (%r13), %rsi          # B
.Lvec_loop1:
    vmovupd (%rdi), %ymm0         # A[i-1], A[i], A[i+1], A[i+2]
    vmovupd 16(%rdi), %ymm1       # A[i+1], A[i+2], A[i+3], A[i+4]
    vmovupd 32(%rdi), %ymm2       # A[i+3], A[i+4], A[i+5], A[i+6]

    vaddpd  %ymm1, %ymm0, %ymm0   # A[i-1]+A[i+1], A[i]+A[i+2], A[i+1]+A[i+3], A[i+2]+A[i+4]
    vaddpd  %ymm2, %ymm0, %ymm0   # A[i-1]+A[i+1]+A[i+3], A[i]+A[i+2]+A[i+4], A[i+1]+A[i+3]+A[i+5], A[i+2]+A[i+4]+A[i+6]

    # Shuffle to align for B[i] = (A[i-1]+A[i]+A[i+1])/3
    # We need sums centered at i, i+1, i+2, i+3
    # Current ymm0 lanes (0-3):
    #   0: A[i-1]+A[i+1]+A[i+3]
    #   1: A[i]+A[i+2]+A[i+4]
    #   2: A[i+1]+A[i+3]+A[i+5]
    #   3: A[i+2]+A[i+4]+A[i+6]

    # This approach is getting complicated with overlapping windows.
    # Revert to simpler scalar vectorization: process 4 elements per iter using 3 loads.
    # Actually, standard way:
    # Load A[i-1..i+2] -> ymm0
    # Load A[i..i+3]   -> ymm1
    # Load A[i+1..i+4] -> ymm2
    # Sum = ymm0 + ymm1 + ymm2 -> contains sums for i, i+1, i+2, i+3
    # Store to B[i..i+3]

    # Let's redo the vector loop body clearly.
    # Address in rdi points to A[i-1]
    # We want to compute B[i], B[i+1], B[i+2], B[i+3]
    # B[i]   = (A[i-1] + A[i]   + A[i+1]) / 3
    # B[i+1] = (A[i]   + A[i+1] + A[i+2]) / 3
    # B[i+2] = (A[i+1] + A[i+2] + A[i+3]) / 3
    # B[i+3] = (A[i+2] + A[i+3] + A[i+4]) / 3

    # Load A[i-1]..A[i+2] (4 elements) -> ymm0
    # Load A[i]..A[i+3]   (4 elements) -> ymm1
    # Load A[i+1]..A[i+4] (4 elements) -> ymm2
    # ymm0 + ymm1 + ymm2 gives exactly the 4 sums needed.
    # Store to B[i]..B[i+3]

    # This requires rdi = A + (i-1)*8
    # Loop condition: i <= n-2 -> i+3 <= n+1? No, max i is n-2.
    # If we process 4 at a time, last i is n-5 (if n-2 - 3 >= 1).
    # Remainder loop handles the rest.

    # Let's restart the function body with this cleaner logic.

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    jmp     .Lrestart

.Lreturn:
    ret

.Lrestart:
    # Re-setup registers
    movq    %rdi, %r15        # tsteps
    movq    %rsi, %r14        # n
    movq    %rdx, %r12        # A
    movq    %rcx, %r13        # B

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %r15, %rdi        # tsteps
    movq    %r14, %rsi        # n
    movq    %r12, %rdx        # A
    movq    %r13, %rcx        # B

    # Constants
    movabsq $0x3fd5555555555555, %rax
    vmovsd  %rax, %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Loop bounds for vector part (4 elements at a time)
    # i goes from 1 to n-2.
    # Vector loop handles i = 1, 5, 9, ... while i+3 <= n-2 -> i <= n-5
    leaq    -4(%rsi), %r8     # n-4
    leaq    -5(%rsi), %r9     # n-5 (max i for vector loop)
    # Actually, easier: calculate end pointer for A.
    # Vector loop processes A[i-1] to A[i+4] -> 6 elements loaded, 4 stored.
    # Last vector iter: i = n-5. Access A[n-6] ... A[n-1]. Valid since n>=3, n-1 is boundary.
    # So A base + (n-5)*8 + 32 = A + (n-5+4)*8 = A + (n-1)*8. Max index n-1. OK.
    leaq    (%rdx, %rsi, 8), %r8      # A + n*8 (one past end)
    leaq    -32(%r8), %r8             # A + (n-4)*8. Loop while src < this? No.
    # Pointer to A[i-1]. Start at A. End at A + (n-5)*8.
    leaq    -40(%rdx, %rsi, 8), %r8   # A + (n-5)*8. Max address for A[i-1] in vector loop.
    # Wait, A[i-1] for i=n-5 is A[n-6]. Address A + (n-6)*8.
    # Loads: A[n-6], A[n-5], A[n-4], A[n-3] (ymm0)
    #        A[n-5], A[n-4], A[n-3], A[n-2] (ymm1)
    #        A[n-4], A[n-3], A[n-2], A[n-1] (ymm2)
    # Max index n-1. OK.
    # So loop while rdi (A[i-1]) <= A + (n-6)*8.
    leaq    -48(%rdx, %rsi, 8), %r8   # A + (n-6)*8

    # Similarly for second loop.

    # This is getting messy with pointers. Use index register.
    # Use rcx as i (index).
    # But rcx is B. Save B to r13.
    movq    %rcx, %r13
    movq    %rdx, %r12
    movq    %rsi, %r14
    movq    %rdi, %r15

    xorl    %ecx, %ecx        # i = 0 (will increment to 1 at start)

.Ltsteps_start:
    # --- Loop 1: B[i] = avg(A[i-1..i+1]) ---
    # Vector part: i = 1 to n-5 step 4
    leaq    1(%rcx), %rax     # i = 1
    movq    %rax, %rcx

    # Check if n-2 < 4 (i.e., n < 6) -> skip vector loop
    leaq    -5(%r14), %rax    # n-5
    cmpq    %rax, %rcx
    jg      .Lscalar1         # if 1 > n-5, skip vector

    # Vector loop
    leaq    (%r12), %rdi      # A base
    leaq    (%r13), %rsi      # B base
.Lvec1:
    # rdi = A, rsi = B, rcx = i
    # Load A[i-1 .. i+2] -> ymm0 (A[rcx-1] .. A[rcx+2])
    vmovupd -8(%rdi, %rcx, 8), %ymm0
    # Load A[i .. i+3] -> ymm1
    vmovupd (%rdi, %rcx, 8), %ymm1
    # Load A[i+1 .. i+4] -> ymm2
    vmovupd 8(%rdi, %rcx, 8), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0

    vmovupd %ymm0, (%rsi, %rcx, 8)  # Store to B[i..i+3]

    addq    $4, %rcx
    cmpq    %rax, %rcx       # compare i with n-5
    jle     .Lvec1

.Lscalar1:
    # Scalar remainder: i from current rcx to n-2
    leaq    -2(%r14), %rax   # n-2
    cmpq    %rax, %rcx
    jg      .Lloop1_done
.Lscalar1_loop:
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    vmovsd  -8(%r12, %rcx, 8), %xmm0
    vaddsd  (%r12, %rcx, 8), %xmm0, %xmm0
    vaddsd  8(%r12, %rcx, 8), %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13, %rcx, 8)
    incq    %rcx
    cmpq    %rax, %rcx
    jle     .Lscalar1_loop

.Lloop1_done:
    # --- Loop 2: A[i] = avg(B[i-1..i+1]) ---
    # Vector part: i = 1 to n-5 step 4
    movq    $1, %rcx
    leaq    -5(%r14), %rax    # n-5
    cmpq    %rax, %rcx
    jg      .Lscalar2

    leaq    (%r13), %rdi      # B base
    leaq    (%r12), %rsi      # A base
.Lvec2:
    vmovupd -8(%rdi, %rcx, 8), %ymm0
    vmovupd (%rdi, %rcx, 8), %ymm1
    vmovupd 8(%rdi, %rcx, 8), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0

    vmovupd %ymm0, (%rsi, %rcx, 8)

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jle     .Lvec2

.Lscalar2:
    leaq    -2(%r14), %rax   # n-2
    cmpq    %rax, %rcx
    jg      .Lloop2_done
.Lscalar2_loop:
    vmovsd  -8(%r13, %rcx, 8), %xmm0
    vaddsd  (%r13, %rcx, 8), %xmm0, %xmm0
    vaddsd  8(%r13, %rcx, 8), %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12, %rcx, 8)
    incq    %rcx
    cmpq    %rax, %rcx
    jle     .Lscalar2_loop

.Lloop2_done:
    decq    %r15
    jnz     .Ltsteps_start

    # Restore and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d
