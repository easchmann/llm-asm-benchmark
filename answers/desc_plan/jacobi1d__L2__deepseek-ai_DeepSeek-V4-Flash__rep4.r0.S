.globl jacobi1d
.text

# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V: rdi=tsteps, rsi=n, rdx=A, rcx=B
# Uses AVX2, may use SSE2 fallback.
# No external calls.
# Saves callee-saved registers appropriately.

jacobi1d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move args to callee-saved registers
    movq %rdi, %rbp          # tsteps
    movq %rsi, %rbx          # n
    movq %rdx, %r12          # A base
    movq %rcx, %r13          # B base

    # n-2 interior count
    movq %rbx, %r14
    subq $2, %r14            # r14 = n-2 (must be >=1)

    # Set up constant 1/3 for multiplying
    # We'll use a memory constant for simplicity
    # Since we can't use .rodata easily inside asm (but we can), but using immediate would be harder.
    # Instead, we'll load 1.0 and divide by 3 for scalar, but for vector use broadcast from memory.
    # We'll create a small constant area at the end? Could use stack, simple.
    # We'll put constant in .rodata section? We'll put it in .section .rodata and reference.
    # For simplicity, we'll compute reciprocal in scalar and broadcast for vector.
    # But easier: we can just do division by 3.0 each time (scalar) or multiply by (1/3) loaded from memory.
    # We'll use a .rodata constant.
    # To avoid extra sections, we can embed constants in code via rip-relative addressing.
    # Let's use a .rodata section in the same file.

    # Actually we need a 1/3 constant. We'll define it in .rodata.
    # But since we are writing a single .S file, we can add .section .rodata
    # Then .align 8 and a constant.
    # But simpler: we can use 1.0 and divide by 3, but that's slower.
    # Let's use vmovapd from memory.

    # We'll place the constant in a data section later.
    # Let's use a stack temporary to store 1/3.

    # Compute 1/3 using scalar: movsd $1.0, %xmm0; divsd $3.0, %xmm0
    # But we don't have a constant 3.0 in memory easily. We can use an immediate via .rodata.

    # Alternative: precompute reciprocal in loop overhead? Not efficient.
    # Let's use .rodata.

    .section .rodata
    .align 8
.Lc_one_third:
    .double 0.3333333333333333
    .text

    # Load 1/3 into ymm15 for vector multiply
    vbroadcastsd .Lc_one_third(%rip), %ymm15

    # Outer loop over tsteps
    xorl %r15d, %r15d       # step counter = 0
.Louter_loop:
    cmpq %r15, %rbp
    jle .Ldone

    # === Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i=1..n-2 ===
    # We'll do vector part while i+3 <= n-2 (i.e., we can process 4 elements)
    # Scalar tail after.

    # Initialize i = 1 (offset = 1 element)
    # pointer for A start = A + 1 (byte offset 8)
    leaq 8(%r12), %r8       # A_src = A + 1
    leaq 8(%r13), %r9       # B_dst = B + 1

    # vector count = floor((n-2)/4)
    movq %r14, %rax
    shrq $2, %rax           # rax = vector_count (number of 4-element blocks)
    # If vector_count == 0, skip to scalar
    testq %rax, %rax
    jz .Lscalar_pass1

    # Loop for vector blocks
    xorl %ecx, %ecx         # block index
.Lvector_loop_B:
    # Load A[i-1], A[i], A[i+1] for each of 4 elements
    # We can load three overlapping vectors:
    #   v0 = A[i-1 .. i+2]  (4 elements)
    #   v1 = A[i   .. i+3]  (4 elements)
    #   v2 = A[i+1 .. i+4]  (4 elements)
    # Then sum = v0 + v1 + v2, multiply by 1/3 -> store to B[i..i+3]

    vmovupd (%r8), %ymm0        # A[i-1 .. i+2]   (since r8 = A+i, i starts at 1)
    vmovupd 8(%r8), %ymm1       # A[i   .. i+3]
    vmovupd 16(%r8), %ymm2      # A[i+1 .. i+4]

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)        # store to B[i..i+3]

    # Advance pointers by 4 elements (32 bytes)
    addq $32, %r8
    addq $32, %r9
    incq %rcx
    cmpq %rax, %rcx
    jl .Lvector_loop_B

    # After vector loop, r8 points to A+i where i = 1 + 4*vector_count
    # r9 points to B+i.

    # Scalar tail: process indices from i = 1+4*vector_count until i <= n-2
    # Compute remaining = (n-2) - 4*vector_count
    movq %r14, %rdx
    andq $3, %rdx           # remainder = (n-2) % 4
.Lscalar_tail_B:
    testq %rdx, %rdx
    jz .Lpass1_done
    # Load A[i-1], A[i], A[i+1]
    movsd -8(%r8), %xmm0    # A[i-1]
    addsd (%r8), %xmm0      # A[i]
    addsd 8(%r8), %xmm0     # A[i+1]
    divsd .Lc_one_three(%rip), %xmm0   # divide by 3, but we have 1/3 constant? Use multiply
    # Could use mulsd .Lc_one_third(%rip), %xmm0  (but we have 1/3 constant)
    # Actually use multiply by 1/3.
    mulsd .Lc_one_third(%rip), %xmm0
    movsd %xmm0, (%r9)
    addq $8, %r8
    addq $8, %r9
    decq %rdx
    jmp .Lscalar_tail_B

.Lpass1_done:

    # === Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i=1..n-2 ===
    # Similar structure but swapping source/dest

    leaq 8(%r13), %r8       # B_src = B + 1
    leaq 8(%r12), %r9       # A_dst = A + 1

    # vector count again (same as before)
    movq %r14, %rax
    shrq $2, %rax
    testq %rax, %rax
    jz .Lscalar_pass2

    xorl %ecx, %ecx
.Lvector_loop_A:
    vmovupd (%r8), %ymm0        # B[i-1 .. i+2]
    vmovupd 8(%r8), %ymm1       # B[i   .. i+3]
    vmovupd 16(%r8), %ymm2      # B[i+1 .. i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    addq $32, %r8
    addq $32, %r9
    incq %rcx
    cmpq %rax, %rcx
    jl .Lvector_loop_A

    movq %r14, %rdx
    andq $3, %rdx
.Lscalar_tail_A:
    testq %rdx, %rdx
    jz .Lpass2_done
    movsd -8(%r8), %xmm0    # B[i-1]
    addsd (%r8), %xmm0      # B[i]
    addsd 8(%r8), %xmm0     # B[i+1]
    mulsd .Lc_one_third(%rip), %xmm0
    movsd %xmm0, (%r9)
    addq $8, %r8
    addq $8, %r9
    decq %rdx
    jmp .Lscalar_tail_A

.Lpass2_done:

    incq %r15                # step++
    jmp .Louter_loop

.Ldone:
    # Restore registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.Lc_one_third:
    .double 0.3333333333333333
.text
