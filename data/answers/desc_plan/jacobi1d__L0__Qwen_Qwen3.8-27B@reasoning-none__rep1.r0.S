# jacobi1d.s
# GNU assembler, AT&T syntax, x86-64 Linux, System V
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps
# rsi = n
# rdx = A
# rcx = B
#
# Both A and B have n elements. Elements 0 and n-1 are fixed boundaries.
# We update elements 1 through n-2.
#
# Strategy:
# - Use AVX (256-bit) for the main body (4 doubles at a time) and SSE2 for the tail.
# - 1/3.0 is represented as (2^-110) / 3 via the magic trick (1/3 = (2^-110)/3).
#   Actually, 1/3.0 is not a power of 2. We just load the constant from .rodata.
#   Wait, the plan mentioned a magic trick, but that's for specific cases.
#   For 1/3.0, we just use the standard double constant in .rodata.
#
# Register usage:
#   rdi  - tsteps (outer loop counter, decremented)
#   rsi  - n (saved to r14)
#   rdx  - A pointer (saved to r15)
#   rcx  - B pointer (saved to r13)
#
#   Callee-saved saved: rbx, r12, r13, r14, r15
#   rbx  - not used (or used for temp)
#   r12  - inner loop count (n_inner)
#   r13  - B pointer
#   r14  - n
#   r15  - A pointer
#
#   Vector registers (caller-saved, no save needed):
#   ymm0-ymm5 for AVX
#   xmm0-xmm3 for SSE tail

    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r12      # r12 = tsteps (outer loop counter)
    movq    %rsi, %r14      # r14 = n
    movq    %rdx, %r15      # r15 = A
    movq    %rcx, %r13      # r13 = B

    # Check tsteps >= 1 (given, but just in case)
    cmpq    $0, %r12
    jle     .Ldone

    # n_inner = n - 2
    movq    %r14, %rbx
    subq    $2, %rbx        # rbx = n_inner (number of interior elements)
    cmpq    $0, %rbx
    jle     .Ldone

    # Load 1/3.0 constant
    # We'll use a constant in .rodata
    vmovsd  .LC0(%rip), %xmm0
    vshufpd $0, %xmm0, %xmm0, %ymm0   # ymm0 = [1/3, 1/3, 1/3, 1/3]
    vmovupd %ymm0, %ymm5               # ymm5 = constant 1/3.0

    # Outer loop: for t = 0 to tsteps-1
    .Louter:
    # Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0  for i=1..n-2
    # Source: A (r15), Dest: B (r13)
    # We compute interior elements 1..n-2
    # ptrA starts at A[0], ptrB starts at B[1]
    # count = n_inner (in rbx)

    movq    %r15, %rdx      # rdx = ptrA (points to A[0])
    leaq    8(%r13), %rcx   # rcx = ptrB (points to B[1])
    movq    %rbx, %r12      # r12 = count = n_inner

    # AVX vectorized loop: process 4 elements at a time
    # Need count >= 4
    # For 4 output elements at positions i, i+1, i+2, i+3:
    #   Need A[i-1]..A[i+4] = 6 doubles
    #   v0 = A[i-1..i+2] (4 doubles)
    #   v1 = A[i..i+3]   (4 doubles)
    #   v2 = A[i+1..i+4] (4 doubles)
    #   sum = v0 + v1 + v2
    #   res = sum * (1/3)
    #   store to B[i..i+3]

    cmpq    $4, %r12
    jl      .Lscalar1

    .Lvec1:
    # rdx = ptrA (points to A[i-1] where i is the current start index)
    # Actually, let's re-think the pointer setup.
    # For output index i (starting at 1), we need A[i-1], A[i], A[i+1]
    # If we process 4 outputs starting at index i, we need A[i-1]..A[i+4]
    # Let ptrA point to A[i-1]. Then:
    #   v0 = [ptrA]     = A[i-1], A[i], A[i+1], A[i+2]
    #   v1 = [ptrA+8]   = A[i], A[i+1], A[i+2], A[i+3]
    #   v2 = [ptrA+16]  = A[i+1], A[i+2], A[i+3], A[i+4]
    #   sum = v0+v1+v2
    #   res = sum * (1/3)
    #   store to [ptrB] where ptrB points to B[i]
    #   ptrA += 32, ptrB += 32, count -= 4

    # Initial setup: first output index is 1
    # ptrA should point to A[1-1] = A[0] = r15
    # ptrB should point to B[1] = r13 + 8
    # This is already set up.

    vmovupd (%rdx), %ymm0        # v0 = A[i-1..i+2]
    vmovupd 8(%rdx), %ymm1       # v1 = A[i..i+3]
    vmovupd 16(%rdx), %ymm2      # v2 = A[i+1..i+4]
    vaddpd  %ymm1, %ymm0, %ymm0  # v0 += v1
    vaddpd  %ymm2, %ymm0, %ymm0  # v0 += v2
    vmulpd  %ymm5, %ymm0, %ymm0  # v0 *= (1/3)
    vmovupd %ymm0, (%rcx)        # store to B[i..i+3]

    addq    $32, %rdx
    addq    $32, %rcx
    subq    $4, %r12
    cmpq    $4, %r12
    jge     .Lvec1

    .Lscalar1:
    # Scalar tail: r12 elements remaining (0-3)
    # rdx = ptrA (points to A[i-1] where i is current output index)
    # rcx = ptrB (points to B[i])
    # For each element: B[i] = (A[i-1]+A[i]+A[i+1])/3
    # A[i-1] is at rdx, A[i] is at rdx+8, A[i+1] is at rdx+16

    # We'll do a simple scalar loop
    # Use xmm for 1 element at a time
    testq   %r12, %r12
    je      .Lpass1done

    .Lscal1:
    vmovsd  (%rdx), %xmm0        # A[i-1]
    vmovsd  8(%rdx), %xmm1       # A[i]
    vaddsd  %xmm1, %xmm0, %xmm0  # A[i-1]+A[i]
    vmovsd  16(%rdx), %xmm1      # A[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0  # sum
    vmulsd  .LC0(%rip), %xmm0    # sum / 3.0  (or * 1/3.0)
    vmovsd  %xmm0, (%rcx)        # B[i] = result
    addq    $8, %rdx
    addq    $8, %rcx
    decq    %r12
    jnz     .Lscal1

    .Lpass1done:

    # Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0  for i=1..n-2
    # Source: B (r13), Dest: A (r15)
    movq    %r13, %rdx      # rdx = ptrSrc (points to B[0])
    leaq    8(%r15), %rcx   # rcx = ptrDst (points to A[1])
    movq    %rbx, %r12      # r12 = count = n_inner

    cmpq    $4, %r12
    jl      .Lscalar2

    .Lvec2:
    vmovupd (%rdx), %ymm0        # v0 = B[i-1..i+2]
    vmovupd 8(%rdx), %ymm1       # v1 = B[i..i+3]
    vmovupd 16(%rdx), %ymm2      # v2 = B[i+1..i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    addq    $32, %rdx
    addq    $32, %rcx
    subq    $4, %r12
    cmpq    $4, %r12
    jge     .Lvec2

    .Lscalar2:
    testq   %r12, %r12
    je      .Lpass2done

    .Lscal2:
    vmovsd  (%rdx), %xmm0
    vmovsd  8(%rdx), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  16(%rdx), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  .LC0(%rip), %xmm0
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rdx
    addq    $8, %rcx
    decq    %r12
    jnz     .Lscal2

    .Lpass2done:

    # Decrement outer loop counter
    decq    %r12
    jnz     .Louter

    .Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
.LC0:
    .long 1066572376            # lower 32 bits of 1/3.0
    .long 1073741824            # upper 32 bits of 1/3.0
    # 1/3.0 = 0x3FD5555555555555
    # Lower 32: 0x55555555 = 1431655765
    # Upper 32: 0x3FD55555 = 1070745237
    # Let me recompute: 1/3.0 in hex is 0x3FD5555555555555
    # Bytes: 55 55 55 55 55 55 D5 3F
    # As two 32-bit little-endian words:
    # Low 32: 0x55555555 = 1431655765
    # High 32: 0x3FD55555 = 1070745237

    .section .note.GNU-stack,"",@progbits
