    .globl jacobi1d
    .text
    .p2align 4

# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# System V AMD64 calling convention:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A
#   %rcx = B
#
# We need to preserve: rbx, rbp, rsp, r12-r15, xmm0-15 (callee-saved xmm is xmm6-15 in SysV, but actually SysV says xmm0-7 are caller-saved, xmm8-15 are callee-saved)
# Actually in System V AMD64 ABI:
#   Caller-saved: rax, rcx, rdx, rsi, rdi, r8-r11, xmm0-7
#   Callee-saved: rbx, rbp, rsp, r12-r15, xmm8-15
#
# We'll use:
#   rdi = tsteps (loop counter for outer)
#   rsi = n
#   rdx = A
#   rcx = B
#
# We need to save some general registers and use stack for temporaries if needed.

jacobi1d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save the arguments in callee-saved registers
    movq    %rdi, %r12      # r12 = tsteps
    movq    %rsi, %r13      # r13 = n
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

    # Compute n-1 for the inner loop upper bound
    # We'll loop i from 1 to n-2 inclusive, so count = n - 2
    leaq    -2(%r13), %r11  # r11 = n - 2 (number of elements to update)
    
    # If n < 3, nothing to do, but problem states n >= 3 so n-2 >= 1
    # Check if r12 (tsteps) is 0, return if so
    cmpq    $0, %r12
    jle     .Ldone

    # We need to do tsteps iterations of the outer loop
    # Each outer iteration has two inner loops

    # Pre-compute pointers:
    # A base: r14
    # B base: r15

    # For the first inner loop (B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0):
    # i goes from 1 to n-2
    # A[i-1] is at A + 8*(i-1)
    # A[i]   is at A + 8*i
    # A[i+1] is at A + 8*(i+1)
    # B[i]   is at B + 8*i

    # For the second inner loop (A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0):
    # Similar with B and A swapped roles.

    # We'll use scalar SSE2/AVX operations for simplicity and correctness.
    # Let's use xmm registers for loading and adding.

    # The constant 1/3.0 in double precision:
    # 1.0/3.0 = 0.333333333333333314829616256247390992939472198486328125
    # In hex: 0x3FD5555555555555
    # Let's define it as an immediate or load from a constant.

    # We'll use movsd with immediate via a local constant, or just use a division by 3.0.
    # Actually, let's just add the three values and divide by 3.0 using divsd.
    # Or multiply by 1/3.0. Division is simpler to write correctly.

    # Let me define the constant 3.0 for division:
    # 3.0 = 0x4008000000000000

    # Actually, I'll just use divsd with an immediate loaded into a register, or use a multiply.
    # Let me use a movaps/movsd to load 3.0 or 1/3.0.

    # Simplest: add the three values, then divide by 3.0
    # I'll load 3.0 into an xmm register once.

    # Let me create a constant for 3.0 on the stack or use an immediate.
    # I'll use a local label.

    # Actually, let me just inline the constant. I'll use:
    # movsd $0x4008000000000000, %xmm1  -- but movsd doesn't take immediate in AT&T for x86-64? 
    # Actually, we can use movd or a memory load. Let me use a constant pool.

    # Let me use a simpler approach: store 3.0 on the stack.

    subq    $32, %rsp          # make room for two doubles (3.0 and maybe alignment)
    movq    $0x4008000000000000, -8(%rsp)  # 3.0 as double
    movq    $0, -16(%rsp)      # padding / zero (not really needed but for alignment)

    # Outer loop: tsteps times
.Louter_loop:
    # --- First inner loop: compute B[i] from A ---
    # i = 1, 2, ..., n-2
    # Use r10 as index (i)
    movq    $1, %r10           # i = 1

    # Upper bound for i is n-2, which is in r11. We loop while i < n-1, i.e., i <= n-2.
    # So we loop while r10 < n-1, or equivalently r10 <= n-2.
    # Let me use: while r10 < (n-1)

    leaq    -1(%r13), %r8      # r8 = n - 1

.Lfirst_inner:
    # Load A[i-1], A[i], A[i+1]
    # A is in r14
    # i is in r10
    # A + 8*(i-1) = A + 8*i - 8
    # A + 8*i
    # A + 8*(i+1) = A + 8*i + 8

    # Let me compute base = A + 8*i
    leaq    (%r14,%r10,8), %rax  # rax = A + 8*i

    movsd   -8(%rax), %xmm0       # xmm0 = A[i-1]
    movsd   (%rax), %xmm1         # xmm1 = A[i]
    movsd   8(%rax), %xmm2        # xmm2 = A[i+1]

    # Add them up
    addsd   %xmm1, %xmm0          # xmm0 = A[i-1] + A[i]
    addsd   %xmm2, %xmm0          # xmm0 = A[i-1] + A[i] + A[i+1]

    # Divide by 3.0
    movsd   -8(%rsp), %xmm3       # xmm3 = 3.0
    divsd   %xmm3, %xmm0          # xmm0 = sum / 3.0

    # Store to B[i]
    # B is in r15, B + 8*i
    leaq    (%r15,%r10,8), %rax  # rax = B + 8*i
    movsd   %xmm0, (%rax)        # B[i] = xmm0

    # Increment i
    incq    %r10
    cmpq    %r8, %r10            # i < n-1 ?
    jl      .Lfirst_inner

    # --- Second inner loop: compute A[i] from B ---
    # i = 1, 2, ..., n-2
    movq    $1, %r10           # i = 1

.Lsecond_inner:
    # Load B[i-1], B[i], B[i+1]
    leaq    (%r15,%r10,8), %rax  # rax = B + 8*i

    movsd   -8(%rax), %xmm0       # xmm0 = B[i-1]
    movsd   (%rax), %xmm1         # xmm1 = B[i]
    movsd   8(%rax), %xmm2        # xmm2 = B[i+1]

    # Add them up
    addsd   %xmm1, %xmm0          # xmm0 = B[i-1] + B[i]
    addsd   %xmm2, %xmm0          # xmm0 = B[i-1] + B[i] + B[i+1]

    # Divide by 3.0
    movsd   -8(%rsp), %xmm3       # xmm3 = 3.0
    divsd   %xmm3, %xmm0          # xmm0 = sum / 3.0

    # Store to A[i]
    leaq    (%r14,%r10,8), %rax  # rax = A + 8*i
    movsd   %xmm0, (%rax)        # A[i] = xmm0

    # Increment i
    incq    %r10
    cmpq    %r8, %r10            # i < n-1 ?
    jl      .Lsecond_inner

    # Decrement tsteps
    decq    %r12
    cmpq    $0, %r12
    jg      .Louter_loop

.Ldone:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .p2align 3
.Lconst3:
    .quad   0x4008000000000000  # 3.0
